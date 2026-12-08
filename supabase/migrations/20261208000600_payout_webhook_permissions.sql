begin;
create or replace function public.update_withdrawal_status(p_withdrawal_id uuid,p_status public.payout_status,p_transfer_reference text default null,p_failure_reason text default null)
returns void language plpgsql security definer set search_path = public as $$
declare v_request public.withdrawal_requests; v_wallet public.wallets;
begin
  if auth.uid() is not null and not public.has_role(array['finance_admin','super_admin']::public.app_role[]) then raise exception 'Not authorised to process payouts'; end if;
  select * into v_request from public.withdrawal_requests where id=p_withdrawal_id for update;
  if not found then raise exception 'Payout request not found'; end if;
  if v_request.status=p_status and (p_transfer_reference is null or v_request.transfer_reference=p_transfer_reference) then return; end if;
  if p_status='paid' and coalesce(trim(p_transfer_reference),'')='' then raise exception 'A verified bank transfer reference is required before marking paid'; end if;
  if v_request.status in ('paid','cancelled','rejected') then raise exception 'This payout is already closed'; end if;
  if p_status in ('failed','cancelled','rejected') then
    select * into v_wallet from public.wallets where user_id=v_request.user_id and wallet_type=v_request.wallet_type for update;
    update public.wallets set balance_kobo=balance_kobo+v_request.amount_kobo,updated_at=now() where id=v_wallet.id returning * into v_wallet;
    insert into public.wallet_ledger(wallet_id,user_id,wallet_type,direction,amount_kobo,balance_after_kobo,transaction_type,reference_type,reference_id,idempotency_key,description,created_by)
    values(v_wallet.id,v_request.user_id,v_request.wallet_type,'credit',v_request.amount_kobo,v_wallet.balance_kobo,'withdrawal_reversal','withdrawal',v_request.id,'withdrawal-reversal:'||v_request.id::text,'Funds returned after payout did not complete',auth.uid()) on conflict(idempotency_key) do nothing;
  end if;
  update public.withdrawal_requests set status=p_status,transfer_reference=coalesce(p_transfer_reference,transfer_reference),failure_reason=p_failure_reason,processed_at=case when p_status in ('paid','failed','cancelled','rejected') then now() else processed_at end,processed_by=auth.uid(),updated_at=now() where id=p_withdrawal_id;
end; $$;
grant execute on function public.update_withdrawal_status(uuid,public.payout_status,text,text) to service_role;
commit;
