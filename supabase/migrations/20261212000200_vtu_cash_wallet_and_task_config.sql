begin;

-- Real-money balance used only for airtime/data and other direct purchases.
alter table public.payment_transactions drop constraint if exists payment_transactions_funding_wallet_type_check;
alter table public.payment_transactions add constraint payment_transactions_funding_wallet_type_check check (funding_wallet_type in ('task','advertiser','cash'));

alter table public.platform_tasks add column if not exists task_config jsonb not null default '{}'::jsonb;
alter table public.platform_tasks add column if not exists expires_at timestamptz;
update public.platform_tasks set expires_at=created_at+interval '24 hours' where expires_at is null;

-- Keep cash wallet available for every existing and newly-created Tasker.
insert into public.wallets(user_id,wallet_type)
select id,'cash'::public.wallet_type from public.profiles where primary_role in ('tasker','customer')
on conflict(user_id,wallet_type) do nothing;

create or replace function public.create_user_wallets()
returns trigger language plpgsql security definer set search_path=public as $$
begin
  insert into public.wallets(user_id,wallet_type) values(new.id,'task'),(new.id,'affiliate'),(new.id,'cash') on conflict do nothing;
  return new;
end; $$;

-- Recreate payment fulfilment so Paystack top-ups credit the selected real-money wallet.
create or replace function public.fulfill_successful_payment(p_provider_reference text,p_provider_transaction_id text,p_raw_response jsonb)
returns uuid language plpgsql security definer set search_path=public as $$
declare v_payment public.payment_transactions; v_ledger uuid;
begin
  select * into v_payment from public.payment_transactions where provider_reference=p_provider_reference for update;
  if not found then raise exception 'Payment reference not found'; end if;
  if v_payment.status='success' then return v_payment.id; end if;
  update public.payment_transactions set status='success',provider_transaction_id=p_provider_transaction_id,paid_at=now(),raw_response=p_raw_response,updated_at=now() where id=v_payment.id;
  if v_payment.purpose='wallet_funding' then
    if v_payment.funding_wallet_type not in ('task','advertiser','cash') then raise exception 'Invalid wallet funding destination'; end if;
    v_ledger:=public.credit_wallet(v_payment.user_id,v_payment.funding_wallet_type::public.wallet_type,v_payment.amount_kobo,'wallet_funding','payment',v_payment.id,'paystack-wallet:'||v_payment.provider_reference,'Real-money wallet funded through Paystack',null);
  elsif v_payment.purpose='campaign' then
    update public.campaigns set status='pending_review',updated_at=now() where id=v_payment.related_id and advertiser_id=v_payment.user_id;
    update public.campaign_orders set payment_status='success' where campaign_id=v_payment.related_id;
  elsif v_payment.purpose='subscription' then
    update public.user_subscriptions set status='active',starts_at=now(),ends_at=now()+interval '1 month',updated_at=now() where id=v_payment.related_id and user_id=v_payment.user_id;
    perform public.qualify_referral(v_payment.user_id) where exists(select 1 from public.referrals where referred_user_id=v_payment.user_id and status='pending');
  end if;
  return v_payment.id;
end; $$;

-- VTU reserve and refund exclusively against the real-money cash wallet.
create or replace function public.vtu_reserve_order(
 p_service_type text,p_network_name text,p_network_id text,p_phone text,p_amount_kobo bigint,
 p_plan_code text,p_plan_name text,p_request_id text
) returns uuid language plpgsql security definer set search_path=public as $$
declare v_user uuid:=auth.uid(); v_wallet public.wallets; v_order uuid; v_enabled boolean; v_networks jsonb;
begin
 if v_user is null or not public.has_role(array['tasker']::public.app_role[]) then raise exception 'Tasker account required'; end if;
 if exists(select 1 from public.profiles where id=v_user and account_status<>'active') then raise exception 'Your account is not active for purchases'; end if;
 if p_service_type not in ('airtime','data') then raise exception 'Invalid VTU service'; end if;
 if p_phone !~ '^0[789][01][0-9]{8}$' then raise exception 'Enter a valid Nigerian mobile number'; end if;
 if p_amount_kobo<5000 then raise exception 'Minimum purchase amount is ₦50'; end if;
 select coalesce((value#>>'{}')::boolean,false) into v_enabled from public.platform_settings where key='vtu_enabled';
 if not coalesce(v_enabled,false) then raise exception 'Airtime and data purchases are temporarily unavailable'; end if;
 select value into v_networks from public.platform_settings where key='vtu_networks';
 if coalesce((v_networks->>p_network_id)::boolean,false)=false then raise exception 'This network is currently unavailable'; end if;
 if exists(select 1 from public.vtu_orders where request_id=p_request_id) then raise exception 'Duplicate purchase request'; end if;
 insert into public.wallets(user_id,wallet_type) values(v_user,'cash') on conflict(user_id,wallet_type) do nothing;
 select * into v_wallet from public.wallets where user_id=v_user and wallet_type='cash' for update;
 if not found or v_wallet.balance_kobo<p_amount_kobo then raise exception 'Insufficient real-money balance. Add funds to your Airtime & Data wallet.'; end if;
 update public.wallets set balance_kobo=balance_kobo-p_amount_kobo,updated_at=now() where id=v_wallet.id returning * into v_wallet;
 insert into public.wallet_ledger(wallet_id,user_id,wallet_type,direction,amount_kobo,balance_after_kobo,transaction_type,reference_type,idempotency_key,description,created_by)
 values(v_wallet.id,v_user,'cash','debit',p_amount_kobo,v_wallet.balance_kobo,'vtu_purchase','vtu','vtu-reserve:'||p_request_id,'Airtime/data purchase reservation',v_user);
 insert into public.vtu_orders(user_id,service_type,network_name,network_id,recipient_phone,amount_kobo,data_plan_code,data_plan_name,request_id)
 values(v_user,p_service_type,p_network_name,p_network_id,p_phone,p_amount_kobo,p_plan_code,p_plan_name,p_request_id) returning id into v_order;
 return v_order;
end; $$;

create or replace function public.vtu_finalize_order(p_order_id uuid,p_status text,p_provider_order_id text,p_provider_status text,p_remark text,p_response jsonb)
returns void language plpgsql security definer set search_path=public as $$
declare v_order public.vtu_orders; v_wallet public.wallets;
begin
 if auth.role()<>'service_role' and not public.has_role(array['super_admin']::public.app_role[]) then raise exception 'Not authorized'; end if;
 select * into v_order from public.vtu_orders where id=p_order_id for update;
 if not found then raise exception 'VTU order not found'; end if;
 if v_order.status in ('successful','failed','refunded') then return; end if;
 if p_status not in ('pending','successful','failed') then raise exception 'Invalid provider status'; end if;
 update public.vtu_orders set status=p_status,provider_order_id=coalesce(p_provider_order_id,provider_order_id),provider_status=p_provider_status,provider_remark=p_remark,provider_response=p_response,updated_at=now(),completed_at=case when p_status in ('successful','failed') then now() else null end where id=p_order_id;
 if p_status='failed' then
  select * into v_wallet from public.wallets where user_id=v_order.user_id and wallet_type='cash' for update;
  if found then
   update public.wallets set balance_kobo=balance_kobo+v_order.amount_kobo,updated_at=now() where id=v_wallet.id returning * into v_wallet;
   insert into public.wallet_ledger(wallet_id,user_id,wallet_type,direction,amount_kobo,balance_after_kobo,transaction_type,reference_type,reference_id,idempotency_key,description)
   values(v_wallet.id,v_order.user_id,'cash','credit',v_order.amount_kobo,v_wallet.balance_kobo,'vtu_refund','vtu',v_order.id,'vtu-refund:'||v_order.request_id,'Refund for failed airtime/data purchase') on conflict(idempotency_key) do nothing;
  end if;
  update public.vtu_orders set status='refunded',updated_at=now() where id=p_order_id;
 end if;
end; $$;

revoke all on function public.vtu_reserve_order(text,text,text,text,bigint,text,text,text) from public;
grant execute on function public.vtu_reserve_order(text,text,text,text,bigint,text,text,text) to authenticated;
revoke all on function public.vtu_finalize_order(uuid,text,text,text,text,jsonb) from public,authenticated;
grant execute on function public.vtu_finalize_order(uuid,text,text,text,text,jsonb) to service_role;
grant execute on function public.fulfill_successful_payment(text,text,jsonb) to service_role;
commit;
