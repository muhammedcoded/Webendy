begin;

create or replace function public.update_withdrawal_status(p_withdrawal_id uuid,p_status public.payout_status,p_transfer_reference text default null,p_failure_reason text default null)
returns void language plpgsql security definer set search_path = public as $$
declare v_request public.withdrawal_requests; v_task_wallet public.wallets; v_aff_wallet public.wallets;
begin
  if auth.uid() is not null and not public.has_role(array['finance_admin','super_admin']::public.app_role[]) then raise exception 'Not authorised to process payouts'; end if;
  select * into v_request from public.withdrawal_requests where id=p_withdrawal_id for update;
  if not found then raise exception 'Payout request not found'; end if;
  if v_request.status=p_status then return; end if;
  if v_request.status in ('paid','failed','cancelled','rejected') then raise exception 'This payout is already closed'; end if;
  if p_status='paid' and coalesce(trim(p_transfer_reference),'')='' then raise exception 'A verified bank transfer reference is required before marking paid'; end if;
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
  insert into public.audit_logs(actor_id,action,entity_type,entity_id,after_data) values(auth.uid(),'payout_status_updated','withdrawal_request',p_withdrawal_id::text,jsonb_build_object('status',p_status,'transfer_reference',p_transfer_reference,'failure_reason',p_failure_reason));
end; $$;

create or replace function public.reverse_paid_withdrawal(p_payout_reference text,p_reason text)
returns void language plpgsql security definer set search_path = public as $$
declare v_request public.withdrawal_requests; v_task_wallet public.wallets; v_aff_wallet public.wallets;
begin
  select * into v_request from public.withdrawal_requests where payout_reference=p_payout_reference for update;
  if not found then raise exception 'Payout reference not found'; end if;
  if v_request.status='failed' then return; end if;
  if v_request.status<>'paid' then raise exception 'Only a paid payout can be reversed'; end if;
  if v_request.task_amount_kobo>0 then
    select * into v_task_wallet from public.wallets where user_id=v_request.user_id and wallet_type='task' for update;
    update public.wallets set balance_kobo=balance_kobo+v_request.task_amount_kobo,updated_at=now() where id=v_task_wallet.id returning * into v_task_wallet;
    insert into public.wallet_ledger(wallet_id,user_id,wallet_type,direction,amount_kobo,balance_after_kobo,transaction_type,reference_type,reference_id,idempotency_key,description)
    values(v_task_wallet.id,v_request.user_id,'task','credit',v_request.task_amount_kobo,v_task_wallet.balance_kobo,'withdrawal_reversal','withdrawal',v_request.id,'withdrawal-reversed-task:'||v_request.id::text,'Task payout returned by bank: '||coalesce(p_reason,'reversed')) on conflict(idempotency_key) do nothing;
  end if;
  if v_request.affiliate_amount_kobo>0 then
    select * into v_aff_wallet from public.wallets where user_id=v_request.user_id and wallet_type='affiliate' for update;
    update public.wallets set balance_kobo=balance_kobo+v_request.affiliate_amount_kobo,updated_at=now() where id=v_aff_wallet.id returning * into v_aff_wallet;
    insert into public.wallet_ledger(wallet_id,user_id,wallet_type,direction,amount_kobo,balance_after_kobo,transaction_type,reference_type,reference_id,idempotency_key,description)
    values(v_aff_wallet.id,v_request.user_id,'affiliate','credit',v_request.affiliate_amount_kobo,v_aff_wallet.balance_kobo,'withdrawal_reversal','withdrawal',v_request.id,'withdrawal-reversed-affiliate:'||v_request.id::text,'Affiliate payout returned by bank: '||coalesce(p_reason,'reversed')) on conflict(idempotency_key) do nothing;
  end if;
  update public.withdrawal_requests set status='failed',failure_reason=coalesce(p_reason,'Transfer reversed by payment provider'),updated_at=now(),processed_at=now() where id=v_request.id;
  insert into public.audit_logs(actor_id,action,entity_type,entity_id,after_data) values(null,'payout_transfer_reversed','withdrawal_request',v_request.id::text,jsonb_build_object('payout_reference',p_payout_reference,'reason',p_reason));
end; $$;

grant execute on function public.reverse_paid_withdrawal(text,text) to service_role;
grant execute on function public.update_withdrawal_status(uuid,public.payout_status,text,text) to authenticated,service_role;
commit;
