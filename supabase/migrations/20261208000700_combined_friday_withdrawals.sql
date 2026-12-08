begin;
alter table public.withdrawal_requests add column if not exists task_amount_kobo bigint not null default 0 check(task_amount_kobo>=0);
alter table public.withdrawal_requests add column if not exists affiliate_amount_kobo bigint not null default 0 check(affiliate_amount_kobo>=0);

create or replace function public.request_withdrawal(p_wallet_type public.wallet_type,p_amount_kobo bigint,p_bank_account_id uuid,p_idempotency_key text)
returns uuid language plpgsql security definer set search_path = public as $$
declare
  v_user uuid:=auth.uid(); v_bank public.bank_accounts; v_task_wallet public.wallets; v_aff_wallet public.wallets;
  v_id uuid; v_reference text; v_day int; v_scheduled date; v_min bigint;
  v_task_amount bigint:=0; v_affiliate_amount bigint:=0; v_total bigint:=0;
begin
  if v_user is null then raise exception 'Authentication required'; end if;
  if p_amount_kobo<=0 or coalesce(trim(p_idempotency_key),'')='' then raise exception 'Valid amount and request key are required'; end if;
  -- Lock the profile to serialize all wallet withdrawals for this user, including cross-wallet requests.
  perform 1 from public.profiles where id=v_user for update;
  select id into v_id from public.withdrawal_requests where request_key=p_idempotency_key;
  if v_id is not null then return v_id; end if;
  if exists(select 1 from public.withdrawal_requests where user_id=v_user and requested_at>=date_trunc('week',now()) and requested_at<date_trunc('week',now())+interval '7 days') then raise exception 'Only one withdrawal request is allowed per weekly cycle'; end if;
  select * into v_bank from public.bank_accounts where id=p_bank_account_id and user_id=v_user and verification_status='verified';
  if not found then raise exception 'Select a verified bank account'; end if;
  select * into v_task_wallet from public.wallets where user_id=v_user and wallet_type='task' for update;
  select * into v_aff_wallet from public.wallets where user_id=v_user and wallet_type='affiliate' for update;
  if p_wallet_type='affiliate' then
    select (value#>>'{}')::bigint into v_min from public.platform_settings where key='affiliate_min_withdrawal_kobo';
    if p_amount_kobo<coalesce(v_min,600000) then raise exception 'Affiliate withdrawal minimum is ₦6,000'; end if;
    v_affiliate_amount:=p_amount_kobo;
    if coalesce(v_aff_wallet.balance_kobo,0)<v_affiliate_amount then raise exception 'Insufficient affiliate wallet balance'; end if;
  elsif p_wallet_type='task' then
    v_task_amount:=p_amount_kobo;
    if coalesce(v_task_wallet.balance_kobo,0)<v_task_amount then raise exception 'Insufficient task wallet balance'; end if;
  elsif p_wallet_type='combined' then
    v_total:=coalesce(v_task_wallet.balance_kobo,0)+coalesce(v_aff_wallet.balance_kobo,0);
    if v_total<p_amount_kobo then raise exception 'Combined withdrawal exceeds your available task and affiliate wallet balances'; end if;
    v_task_amount:=least(coalesce(v_task_wallet.balance_kobo,0),p_amount_kobo);
    v_affiliate_amount:=p_amount_kobo-v_task_amount;
  else
    raise exception 'Unsupported withdrawal wallet type';
  end if;
  v_day:=extract(isodow from now());
  if p_wallet_type='affiliate' then v_scheduled:=current_date+case when v_day<=2 then 2-v_day else 9-v_day end;
  else v_scheduled:=current_date+case when v_day<=5 then 5-v_day else 12-v_day end; end if;
  v_reference:='WD-'||to_char(now(),'YYMMDD')||'-'||upper(substr(replace(gen_random_uuid()::text,'-',''),1,8));
  if v_task_amount>0 then
    update public.wallets set balance_kobo=balance_kobo-v_task_amount,updated_at=now() where id=v_task_wallet.id returning * into v_task_wallet;
    insert into public.wallet_ledger(wallet_id,user_id,wallet_type,direction,amount_kobo,balance_after_kobo,transaction_type,reference_type,idempotency_key,description)
    values(v_task_wallet.id,v_user,'task','debit',v_task_amount,v_task_wallet.balance_kobo,'withdrawal_reserve','withdrawal','withdrawal-task:'||p_idempotency_key,'Task wallet reserved for payout');
  end if;
  if v_affiliate_amount>0 then
    update public.wallets set balance_kobo=balance_kobo-v_affiliate_amount,updated_at=now() where id=v_aff_wallet.id returning * into v_aff_wallet;
    insert into public.wallet_ledger(wallet_id,user_id,wallet_type,direction,amount_kobo,balance_after_kobo,transaction_type,reference_type,idempotency_key,description)
    values(v_aff_wallet.id,v_user,'affiliate','debit',v_affiliate_amount,v_aff_wallet.balance_kobo,'withdrawal_reserve','withdrawal','withdrawal-affiliate:'||p_idempotency_key,'Affiliate wallet reserved for payout');
  end if;
  insert into public.withdrawal_requests(payout_reference,request_key,user_id,wallet_type,bank_account_id,amount_kobo,task_amount_kobo,affiliate_amount_kobo,status,scheduled_for)
  values(v_reference,p_idempotency_key,v_user,p_wallet_type,p_bank_account_id,p_amount_kobo,v_task_amount,v_affiliate_amount,'pending',v_scheduled) returning id into v_id;
  update public.wallet_ledger set reference_id=v_id where idempotency_key in ('withdrawal-task:'||p_idempotency_key,'withdrawal-affiliate:'||p_idempotency_key);
  return v_id;
end; $$;

create or replace function public.update_withdrawal_status(p_withdrawal_id uuid,p_status public.payout_status,p_transfer_reference text default null,p_failure_reason text default null)
returns void language plpgsql security definer set search_path = public as $$
declare v_request public.withdrawal_requests; v_task_wallet public.wallets; v_aff_wallet public.wallets;
begin
  if auth.uid() is not null and not public.has_role(array['finance_admin','super_admin']::public.app_role[]) then raise exception 'Not authorised to process payouts'; end if;
  select * into v_request from public.withdrawal_requests where id=p_withdrawal_id for update;
  if not found then raise exception 'Payout request not found'; end if;
  if v_request.status=p_status and (p_transfer_reference is null or v_request.transfer_reference=p_transfer_reference) then return; end if;
  if p_status='paid' and coalesce(trim(p_transfer_reference),'')='' then raise exception 'A verified bank transfer reference is required before marking paid'; end if;
  if v_request.status in ('paid','cancelled','rejected') then raise exception 'This payout is already closed'; end if;
  if p_status in ('failed','cancelled','rejected') then
    if v_request.task_amount_kobo>0 then
      select * into v_task_wallet from public.wallets where user_id=v_request.user_id and wallet_type='task' for update;
      update public.wallets set balance_kobo=balance_kobo+v_request.task_amount_kobo,updated_at=now() where id=v_task_wallet.id returning * into v_task_wallet;
      insert into public.wallet_ledger(wallet_id,user_id,wallet_type,direction,amount_kobo,balance_after_kobo,transaction_type,reference_type,reference_id,idempotency_key,description,created_by)
      values(v_task_wallet.id,v_request.user_id,'task','credit',v_request.task_amount_kobo,v_task_wallet.balance_kobo,'withdrawal_reversal','withdrawal',v_request.id,'withdrawal-reversal-task:'||v_request.id::text,'Task funds returned after payout failure',auth.uid()) on conflict(idempotency_key) do nothing;
    end if;
    if v_request.affiliate_amount_kobo>0 then
      select * into v_aff_wallet from public.wallets where user_id=v_request.user_id and wallet_type='affiliate' for update;
      update public.wallets set balance_kobo=balance_kobo+v_request.affiliate_amount_kobo,updated_at=now() where id=v_aff_wallet.id returning * into v_aff_wallet;
      insert into public.wallet_ledger(wallet_id,user_id,wallet_type,direction,amount_kobo,balance_after_kobo,transaction_type,reference_type,reference_id,idempotency_key,description,created_by)
      values(v_aff_wallet.id,v_request.user_id,'affiliate','credit',v_request.affiliate_amount_kobo,v_aff_wallet.balance_kobo,'withdrawal_reversal','withdrawal',v_request.id,'withdrawal-reversal-affiliate:'||v_request.id::text,'Affiliate funds returned after payout failure',auth.uid()) on conflict(idempotency_key) do nothing;
    end if;
  end if;
  update public.withdrawal_requests set status=p_status,transfer_reference=coalesce(p_transfer_reference,transfer_reference),failure_reason=p_failure_reason,processed_at=case when p_status in ('paid','failed','cancelled','rejected') then now() else processed_at end,processed_by=auth.uid(),updated_at=now() where id=p_withdrawal_id;
end; $$;

grant execute on function public.request_withdrawal(public.wallet_type,bigint,uuid,text) to authenticated;
grant execute on function public.update_withdrawal_status(uuid,public.payout_status,text,text) to authenticated,service_role;
commit;
