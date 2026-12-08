begin;
create or replace function public.create_user_wallets()
returns trigger language plpgsql security definer set search_path = public as $$
begin
  insert into public.wallets(user_id,wallet_type) values(new.id,'task'),(new.id,'affiliate'),(new.id,'advertiser') on conflict do nothing;
  return new;
end; $$;
create or replace function public.fulfill_successful_payment(p_provider_reference text,p_provider_transaction_id text,p_raw_response jsonb)
returns uuid language plpgsql security definer set search_path = public as $$
declare v_payment public.payment_transactions; v_ledger uuid;
begin
  select * into v_payment from public.payment_transactions where provider_reference=p_provider_reference for update;
  if not found then raise exception 'Payment reference not found'; end if;
  if v_payment.status='success' then return v_payment.id; end if;
  update public.payment_transactions set status='success',provider_transaction_id=p_provider_transaction_id,paid_at=now(),raw_response=p_raw_response,updated_at=now() where id=v_payment.id;
  if v_payment.purpose='wallet_funding' then
    v_ledger:=public.credit_wallet(v_payment.user_id,v_payment.funding_wallet_type::public.wallet_type,v_payment.amount_kobo,'wallet_funding','payment',v_payment.id,'paystack-wallet:'||v_payment.provider_reference,'Wallet funded through Paystack',null);
  elsif v_payment.purpose='campaign' then
    update public.campaigns set status='pending_review',updated_at=now() where id=v_payment.related_id and advertiser_id=v_payment.user_id;
    update public.campaign_orders set payment_status='success' where campaign_id=v_payment.related_id;
  elsif v_payment.purpose='subscription' then
    update public.user_subscriptions set status='active',starts_at=now(),ends_at=now()+interval '1 month',updated_at=now() where id=v_payment.related_id and user_id=v_payment.user_id;
    if exists(select 1 from public.referrals where referred_user_id=v_payment.user_id and status='pending') then perform public.qualify_referral(v_payment.user_id); end if;
  end if;
  return v_payment.id;
end; $$;
commit;
