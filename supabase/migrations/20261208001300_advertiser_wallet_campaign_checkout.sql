begin;
create or replace function public.pay_campaign_from_wallet(p_campaign_id uuid,p_idempotency_key text)
returns uuid language plpgsql security definer set search_path = public as $$
declare v_campaign public.campaigns; v_wallet public.wallets; v_amount bigint; v_fee bigint; v_vat bigint; v_order_id uuid; v_tx_id uuid; v_order_number text; v_ledger uuid;
begin
  if auth.uid() is null or not public.has_role(array['advertiser']::public.app_role[]) then raise exception 'Advertiser account required'; end if;
  if coalesce(trim(p_idempotency_key),'')='' then raise exception 'Checkout idempotency key required'; end if;
  select id into v_tx_id from public.payment_transactions where provider_reference='WALLET-'||p_idempotency_key;
  if v_tx_id is not null then return v_tx_id; end if;
  select * into v_campaign from public.campaigns where id=p_campaign_id and advertiser_id=auth.uid() and status='draft' for update;
  if not found then raise exception 'Campaign draft not found'; end if;
  select coalesce(sum(required_quantity::bigint*advertiser_unit_price_kobo),0) into v_amount from public.campaign_tasks where campaign_id=p_campaign_id;
  if v_amount=0 then raise exception 'Add at least one campaign task'; end if;
  if v_amount>v_campaign.budget_kobo then raise exception 'Selected task quantities exceed campaign budget'; end if;
  select (value#>>'{}')::bigint into v_fee from public.platform_settings where key='advertiser_platform_fee_bps';
  select (value#>>'{}')::bigint into v_vat from public.platform_settings where key='vat_bps';
  v_fee:=round(v_campaign.budget_kobo*coalesce(v_fee,500)/10000.0);
  v_vat:=round((v_campaign.budget_kobo+v_fee)*coalesce(v_vat,750)/10000.0);
  v_amount:=v_campaign.budget_kobo+v_fee+v_vat;
  select * into v_wallet from public.wallets where user_id=auth.uid() and wallet_type='advertiser' for update;
  if not found or v_wallet.balance_kobo<v_amount then raise exception 'Insufficient advertiser wallet balance'; end if;
  v_ledger:=public.debit_wallet(auth.uid(),'advertiser',v_amount,'campaign_payment','campaign',p_campaign_id,'campaign-wallet:'||p_idempotency_key,'Advertiser campaign paid from wallet',auth.uid());
  update public.campaigns set platform_fee_kobo=v_fee,vat_kobo=v_vat,total_due_kobo=v_amount,status='pending_review',updated_at=now() where id=p_campaign_id;
  v_order_number:='WBO-'||to_char(now(),'YYMMDD')||'-'||upper(substr(replace(gen_random_uuid()::text,'-',''),1,8));
  insert into public.campaign_orders(campaign_id,advertiser_id,order_number,subtotal_kobo,platform_fee_kobo,vat_kobo,total_kobo,payment_status)
  values(p_campaign_id,auth.uid(),v_order_number,v_campaign.budget_kobo,v_fee,v_vat,v_amount,'success') returning id into v_order_id;
  insert into public.payment_transactions(user_id,purpose,related_id,amount_kobo,currency,status,provider,provider_reference,provider_transaction_id,paid_at,raw_response)
  values(auth.uid(),'campaign',p_campaign_id,v_amount,'NGN','success','wallet','WALLET-'||p_idempotency_key,v_ledger::text,now(),jsonb_build_object('ledger_id',v_ledger,'campaign_order_id',v_order_id)) returning id into v_tx_id;
  insert into public.audit_logs(actor_id,action,entity_type,entity_id,after_data) values(auth.uid(),'campaign_paid_from_wallet','campaign',p_campaign_id::text,jsonb_build_object('amount_kobo',v_amount,'ledger_id',v_ledger));
  return v_tx_id;
end; $$;
grant execute on function public.pay_campaign_from_wallet(uuid,text) to authenticated;
commit;
