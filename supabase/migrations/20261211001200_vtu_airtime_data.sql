begin;

create table if not exists public.vtu_orders (
  id uuid primary key default gen_random_uuid(),
  user_id uuid not null references public.profiles(id) on delete cascade,
  service_type text not null check (service_type in ('airtime','data')),
  network_name text not null,
  network_id text not null,
  recipient_phone text not null,
  amount_kobo bigint not null check (amount_kobo > 0),
  provider_cost_kobo bigint,
  data_plan_code text,
  data_plan_name text,
  request_id text not null unique,
  provider_order_id text,
  status text not null default 'processing' check (status in ('processing','pending','successful','failed','refunded')),
  provider_status text,
  provider_remark text,
  provider_response jsonb,
  created_at timestamptz not null default now(),
  updated_at timestamptz not null default now(),
  completed_at timestamptz
);
create index if not exists vtu_orders_user_created_idx on public.vtu_orders(user_id,created_at desc);
create index if not exists vtu_orders_status_idx on public.vtu_orders(status,created_at);
alter table public.vtu_orders enable row level security;
drop policy if exists vtu_orders_owner_read on public.vtu_orders;
create policy vtu_orders_owner_read on public.vtu_orders for select to authenticated using (user_id=auth.uid() or public.has_role(array['super_admin','finance_admin']::public.app_role[]));

insert into public.platform_settings(key,value,description)
values
 ('vtu_enabled','false'::jsonb,'Enable or disable airtime and data purchases.'),
 ('vtu_markup_percent','0'::jsonb,'Webendy selling markup percentage applied to provider catalogue prices.'),
 ('vtu_networks','{"01":true,"02":true,"03":true,"04":true}'::jsonb,'Enabled ClubKonnect mobile networks.')
on conflict(key) do nothing;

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
 select * into v_wallet from public.wallets where user_id=v_user and wallet_type='task' for update;
 if not found or v_wallet.balance_kobo<p_amount_kobo then raise exception 'Insufficient task wallet balance'; end if;
 update public.wallets set balance_kobo=balance_kobo-p_amount_kobo,updated_at=now() where id=v_wallet.id returning * into v_wallet;
 insert into public.wallet_ledger(wallet_id,user_id,wallet_type,direction,amount_kobo,balance_after_kobo,transaction_type,reference_type,idempotency_key,description,created_by)
 values(v_wallet.id,v_user,'task','debit',p_amount_kobo,v_wallet.balance_kobo,'vtu_purchase','vtu','vtu-reserve:'||p_request_id,'Airtime/data purchase reservation',v_user);
 insert into public.vtu_orders(user_id,service_type,network_name,network_id,recipient_phone,amount_kobo,data_plan_code,data_plan_name,request_id)
 values(v_user,p_service_type,p_network_name,p_network_id,p_phone,p_amount_kobo,p_plan_code,p_plan_name,p_request_id) returning id into v_order;
 return v_order;
end; $$;
revoke all on function public.vtu_reserve_order(text,text,text,text,bigint,text,text,text) from public;
grant execute on function public.vtu_reserve_order(text,text,text,text,bigint,text,text,text) to authenticated;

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
  select * into v_wallet from public.wallets where user_id=v_order.user_id and wallet_type='task' for update;
  update public.wallets set balance_kobo=balance_kobo+v_order.amount_kobo,updated_at=now() where id=v_wallet.id returning * into v_wallet;
  insert into public.wallet_ledger(wallet_id,user_id,wallet_type,direction,amount_kobo,balance_after_kobo,transaction_type,reference_type,reference_id,idempotency_key,description)
  values(v_wallet.id,v_order.user_id,'task','credit',v_order.amount_kobo,v_wallet.balance_kobo,'vtu_refund','vtu',v_order.id,'vtu-refund:'||v_order.request_id,'Refund for failed airtime/data purchase') on conflict(idempotency_key) do nothing;
  update public.vtu_orders set status='refunded',updated_at=now() where id=p_order_id;
 end if;
end; $$;
revoke all on function public.vtu_finalize_order(uuid,text,text,text,text,jsonb) from public,authenticated;
grant execute on function public.vtu_finalize_order(uuid,text,text,text,text,jsonb) to service_role;

commit;
