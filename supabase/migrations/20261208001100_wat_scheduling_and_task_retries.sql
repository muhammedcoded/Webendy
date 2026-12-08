begin;

create or replace function public.accept_campaign_task(p_campaign_task_id uuid)
returns uuid language plpgsql security definer set search_path = public as $$
declare v_user uuid:=auth.uid(); v_task public.campaign_tasks; v_campaign public.campaigns; v_id uuid; v_taken integer; v_existing public.task_assignments;
begin
  if v_user is null or not public.has_role(array['tasker','customer']::public.app_role[]) then raise exception 'Tasker account required'; end if;
  select * into v_task from public.campaign_tasks where id=p_campaign_task_id for update;
  if not found or v_task.status<>'published' then raise exception 'Task is not available'; end if;
  select * into v_campaign from public.campaigns where id=v_task.campaign_id;
  if v_campaign.status<>'running' or (v_campaign.ends_at is not null and v_campaign.ends_at<now()) then raise exception 'Campaign is not active'; end if;
  if v_task.tasker_reward_kobo<=0 then raise exception 'Task reward has not been configured by Webendy'; end if;
  select * into v_existing from public.task_assignments where campaign_task_id=p_campaign_task_id and tasker_id=v_user for update;
  if found then
    if v_existing.status='rejected' then
      update public.task_assignments set status='in_progress',reward_kobo=v_task.tasker_reward_kobo,proof_text=null,proof_url=null,submitted_at=null,reviewed_at=null,reviewed_by=null,reviewer_note=null,updated_at=now() where id=v_existing.id;
      return v_existing.id;
    end if;
    raise exception 'You have already accepted this task';
  end if;
  select count(*) into v_taken from public.task_assignments where campaign_task_id=p_campaign_task_id and status not in ('rejected','cancelled');
  if v_taken>=v_task.required_quantity then raise exception 'Task quantity has been filled'; end if;
  insert into public.task_assignments(campaign_task_id,tasker_id,reward_kobo,status)
  values(p_campaign_task_id,v_user,v_task.tasker_reward_kobo,'in_progress') returning id into v_id;
  return v_id;
end; $$;

create or replace function public.set_tasker_reward(p_catalog_task_id uuid,p_reward_kobo bigint)
returns void language plpgsql security definer set search_path = public as $$
declare v_catalog public.task_catalog;
begin
  if not public.has_role(array['super_admin','manager']::public.app_role[]) then raise exception 'Administrator permission required'; end if;
  select * into v_catalog from public.task_catalog where id=p_catalog_task_id for update;
  if not found then raise exception 'Task catalogue item not found'; end if;
  if p_reward_kobo<1 then raise exception 'Tasker reward must be greater than zero'; end if;
  if p_reward_kobo>v_catalog.advertiser_price_kobo then raise exception 'Tasker reward cannot exceed the advertiser task price'; end if;
  update public.task_catalog set tasker_reward_kobo=p_reward_kobo,updated_at=now() where id=p_catalog_task_id;
end; $$;

create or replace function public.request_withdrawal(p_wallet_type public.wallet_type,p_amount_kobo bigint,p_bank_account_id uuid,p_idempotency_key text)
returns uuid language plpgsql security definer set search_path = public as $$
declare
  v_user uuid:=auth.uid(); v_bank public.bank_accounts; v_task_wallet public.wallets; v_aff_wallet public.wallets;
  v_id uuid; v_reference text; v_day int; v_today date; v_week_start timestamptz; v_scheduled date; v_min bigint;
  v_task_amount bigint:=0; v_affiliate_amount bigint:=0; v_total bigint:=0;
begin
  if v_user is null then raise exception 'Authentication required'; end if;
  if p_amount_kobo<=0 or coalesce(trim(p_idempotency_key),'')='' then raise exception 'Valid amount and request key are required'; end if;
  perform 1 from public.profiles where id=v_user for update;
  select id into v_id from public.withdrawal_requests where request_key=p_idempotency_key;
  if v_id is not null then return v_id; end if;
  v_today:=(now() at time zone 'Africa/Lagos')::date;
  v_week_start:=date_trunc('week',now() at time zone 'Africa/Lagos') at time zone 'Africa/Lagos';
  if exists(select 1 from public.withdrawal_requests where user_id=v_user and requested_at>=v_week_start and requested_at<v_week_start+interval '7 days') then raise exception 'Only one withdrawal request is allowed per weekly cycle'; end if;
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
  else raise exception 'Unsupported withdrawal wallet type'; end if;
  v_day:=extract(isodow from v_today);
  if p_wallet_type='affiliate' then v_scheduled:=v_today+case when v_day<=2 then 2-v_day else 9-v_day end;
  else v_scheduled:=v_today+case when v_day<=5 then 5-v_day else 12-v_day end; end if;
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

create or replace function public.activate_scheduled_campaigns()
returns integer language plpgsql security definer set search_path = public as $$
declare v_count integer;
begin
  update public.campaigns set status='running',updated_at=now() where status='scheduled' and starts_at<=now() and (ends_at is null or ends_at>now());
  get diagnostics v_count=row_count;
  update public.campaigns set status='completed',updated_at=now() where status in ('running','paused') and ends_at is not null and ends_at<=now();
  return v_count;
end; $$;
revoke all on function public.activate_scheduled_campaigns() from public,anon,authenticated;
grant execute on function public.activate_scheduled_campaigns() to service_role;
grant execute on function public.request_withdrawal(public.wallet_type,bigint,uuid,text) to authenticated;
commit;
