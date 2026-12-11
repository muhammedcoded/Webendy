begin;

-- Persist the campaign allocation separately from taxes and gateway charges.
alter table public.campaigns
  add column if not exists task_reward_pool_kobo bigint not null default 0 check (task_reward_pool_kobo >= 0),
  add column if not exists platform_revenue_kobo bigint not null default 0 check (platform_revenue_kobo >= 0);
alter table public.campaign_orders
  add column if not exists task_reward_pool_kobo bigint not null default 0 check (task_reward_pool_kobo >= 0),
  add column if not exists platform_revenue_kobo bigint not null default 0 check (platform_revenue_kobo >= 0);

-- Campaign budget is the advertiser's campaign allocation: 70% funds task rewards,
-- 30% is platform revenue. VAT is calculated separately on platform revenue.
create or replace function public.get_campaign_payable_kobo(p_campaign_id uuid)
returns bigint language plpgsql security definer set search_path=public as $$
declare
  v_campaign public.campaigns;
  v_task_cost bigint;
  v_pool bigint;
  v_revenue bigint;
  v_vat_bps bigint;
  v_vat bigint;
begin
  select * into v_campaign
  from public.campaigns
  where id=p_campaign_id and advertiser_id=auth.uid()
  for update;
  if not found or v_campaign.status<>'draft' then
    raise exception 'Your campaign draft was not found';
  end if;
  if exists (
    select 1 from public.campaign_tasks
    where campaign_id=p_campaign_id
      and (destination_url is null or destination_url !~* '^https?://')
  ) then
    raise exception 'Add a valid destination URL to every campaign task';
  end if;
  select coalesce(sum(required_quantity::bigint*advertiser_unit_price_kobo),0)
    into v_task_cost
  from public.campaign_tasks where campaign_id=p_campaign_id;
  if v_task_cost=0 then raise exception 'Add at least one campaign task'; end if;

  v_pool:=floor(v_campaign.budget_kobo*0.70)::bigint;
  v_revenue:=v_campaign.budget_kobo-v_pool;
  if v_task_cost>v_pool then
    raise exception 'Task rewards exceed the 70%% campaign reward pool. Reduce quantities or reward rates.';
  end if;

  select (value#>>'{}')::bigint into v_vat_bps
  from public.platform_settings where key='vat_bps';
  v_vat:=round(v_revenue*coalesce(v_vat_bps,750)/10000.0);

  update public.campaigns
  set task_reward_pool_kobo=v_pool,
      platform_revenue_kobo=v_revenue,
      platform_fee_kobo=v_revenue,
      vat_kobo=v_vat,
      total_due_kobo=budget_kobo+v_vat,
      updated_at=now()
  where id=p_campaign_id;
  return v_campaign.budget_kobo+v_vat;
end; $$;
grant execute on function public.get_campaign_payable_kobo(uuid) to authenticated;

create or replace function public.pay_campaign_from_wallet(p_campaign_id uuid,p_idempotency_key text)
returns uuid language plpgsql security definer set search_path=public as $$
declare
  v_campaign public.campaigns;
  v_wallet public.wallets;
  v_task_cost bigint;
  v_pool bigint;
  v_revenue bigint;
  v_vat bigint;
  v_vat_bps bigint;
  v_amount bigint;
  v_order_id uuid;
  v_tx_id uuid;
  v_order_number text;
  v_ledger uuid;
begin
  if auth.uid() is null or not public.has_role(array['advertiser']::public.app_role[]) then
    raise exception 'Advertiser account required';
  end if;
  if coalesce(trim(p_idempotency_key),'')='' then raise exception 'Checkout idempotency key required'; end if;
  select id into v_tx_id from public.payment_transactions
  where provider_reference='WALLET-'||p_idempotency_key;
  if v_tx_id is not null then return v_tx_id; end if;

  select * into v_campaign from public.campaigns
  where id=p_campaign_id and advertiser_id=auth.uid() and status='draft' for update;
  if not found then raise exception 'Campaign draft not found'; end if;
  if exists(select 1 from public.campaign_tasks where campaign_id=p_campaign_id and (destination_url is null or destination_url !~* '^https?://')) then
    raise exception 'Add a valid destination URL to every campaign task';
  end if;
  select coalesce(sum(required_quantity::bigint*advertiser_unit_price_kobo),0)
    into v_task_cost from public.campaign_tasks where campaign_id=p_campaign_id;
  if v_task_cost=0 then raise exception 'Add at least one campaign task'; end if;

  v_pool:=floor(v_campaign.budget_kobo*0.70)::bigint;
  v_revenue:=v_campaign.budget_kobo-v_pool;
  if v_task_cost>v_pool then raise exception 'Task rewards exceed the 70%% campaign reward pool.'; end if;
  select (value#>>'{}')::bigint into v_vat_bps from public.platform_settings where key='vat_bps';
  v_vat:=round(v_revenue*coalesce(v_vat_bps,750)/10000.0);
  v_amount:=v_campaign.budget_kobo+v_vat;

  select * into v_wallet from public.wallets
  where user_id=auth.uid() and wallet_type='advertiser' for update;
  if not found or v_wallet.balance_kobo<v_amount then raise exception 'Insufficient advertiser wallet balance'; end if;
  v_ledger:=public.debit_wallet(auth.uid(),'advertiser',v_amount,'campaign_payment','campaign',p_campaign_id,
    'campaign-wallet:'||p_idempotency_key,'Advertiser campaign budget and VAT',auth.uid());

  update public.campaigns set task_reward_pool_kobo=v_pool,platform_revenue_kobo=v_revenue,
    platform_fee_kobo=v_revenue,vat_kobo=v_vat,total_due_kobo=v_amount,status='pending_review',updated_at=now()
  where id=p_campaign_id;
  v_order_number:='WBO-'||to_char(now(),'YYMMDD')||'-'||upper(substr(replace(gen_random_uuid()::text,'-',''),1,8));
  insert into public.campaign_orders(campaign_id,advertiser_id,order_number,subtotal_kobo,platform_fee_kobo,vat_kobo,total_kobo,
    task_reward_pool_kobo,platform_revenue_kobo,payment_status)
  values(p_campaign_id,auth.uid(),v_order_number,v_campaign.budget_kobo,v_revenue,v_vat,v_amount,v_pool,v_revenue,'success')
  returning id into v_order_id;
  insert into public.payment_transactions(user_id,purpose,related_id,amount_kobo,currency,status,provider,provider_reference,
    provider_transaction_id,paid_at,raw_response)
  values(auth.uid(),'campaign',p_campaign_id,v_amount,'NGN','success','wallet','WALLET-'||p_idempotency_key,
    v_ledger::text,now(),jsonb_build_object('ledger_id',v_ledger,'campaign_order_id',v_order_id,
    'task_reward_pool_kobo',v_pool,'platform_revenue_kobo',v_revenue)) returning id into v_tx_id;
  insert into public.audit_logs(actor_id,action,entity_type,entity_id,after_data)
  values(auth.uid(),'campaign_paid_from_wallet','campaign',p_campaign_id::text,
    jsonb_build_object('amount_kobo',v_amount,'task_reward_pool_kobo',v_pool,'platform_revenue_kobo',v_revenue,'vat_kobo',v_vat));
  return v_tx_id;
end; $$;
grant execute on function public.pay_campaign_from_wallet(uuid,text) to authenticated;

-- Apply subscription-specific minimums only to task-wallet withdrawals.
-- Affiliate withdrawals have no minimum; the existing affiliate payout schedule remains.
create or replace function public.request_withdrawal(
  p_wallet_type public.wallet_type,
  p_amount_kobo bigint,
  p_bank_account_id uuid,
  p_idempotency_key text,
  p_transaction_pin text
) returns uuid language plpgsql security definer set search_path=public as $$
declare
  v_user uuid:=auth.uid();
  v_min bigint:=0;
  v_plan_code text;
  v_request_id uuid;
begin
  if v_user is null then raise exception 'Authentication required'; end if;
  if not public.verify_transaction_pin(p_transaction_pin) then
    raise exception 'Transaction PIN is incorrect, not configured, or temporarily locked';
  end if;
  if p_wallet_type='task' then
    -- Use the latest successfully activated subscription, even after expiry.
    select sp.code into v_plan_code
    from public.user_subscriptions us
    join public.subscription_plans sp on sp.id=us.plan_id
    where us.user_id=v_user and us.status in ('active','expired','cancelled')
      and us.starts_at is not null
    order by coalesce(us.starts_at,us.created_at) desc,us.created_at desc
    limit 1;
    if v_plan_code='tasker_premium_monthly' then
      select (value#>>'{}')::bigint into v_min from public.platform_settings where key='task_withdrawal_premium_min_kobo';
      v_min:=coalesce(v_min,705000);
    else
      select (value#>>'{}')::bigint into v_min from public.platform_settings where key='task_withdrawal_starter_min_kobo';
      v_min:=coalesce(v_min,235000);
    end if;
    if p_amount_kobo<v_min then
      raise exception 'Your task-wallet withdrawal has not reached the minimum for your last successfully paid subscription plan.';
    end if;
  elsif p_wallet_type='affiliate' then
    -- Explicitly no minimum for affiliate wallet.
    null;
  else
    raise exception 'Select either your task wallet or affiliate wallet. Combined withdrawals are disabled.';
  end if;
  v_request_id:=public.request_withdrawal(p_wallet_type,p_amount_kobo,p_bank_account_id,p_idempotency_key);
  return v_request_id;
end; $$;
revoke all on function public.request_withdrawal(public.wallet_type,bigint,uuid,text,text) from public,anon;
grant execute on function public.request_withdrawal(public.wallet_type,bigint,uuid,text,text) to authenticated;

-- Referral reward is tied to the plan that was actually paid for.
create or replace function public.qualify_referral(p_referred_user_id uuid)
returns uuid language plpgsql security definer set search_path=public as $$
declare
  v_referral public.referrals;
  v_plan_code text;
  v_reward bigint;
  v_ledger uuid;
begin
  if auth.uid() is not null and not public.has_role(array['finance_admin','super_admin','manager']::public.app_role[]) then
    raise exception 'Not authorised to qualify referrals';
  end if;
  select * into v_referral from public.referrals
  where referred_user_id=p_referred_user_id for update;
  if not found then raise exception 'Referral not found'; end if;
  if v_referral.status='rewarded' then
    select id into v_ledger from public.wallet_ledger
    where idempotency_key='affiliate-referral:'||v_referral.id::text;
    return v_ledger;
  end if;
  select sp.code into v_plan_code
  from public.user_subscriptions us
  join public.subscription_plans sp on sp.id=us.plan_id
  where us.user_id=p_referred_user_id and us.status='active' and us.starts_at is not null
  order by us.starts_at desc,us.created_at desc limit 1;
  if v_plan_code='tasker_premium_monthly' then
    select (value#>>'{}')::bigint into v_reward from public.platform_settings where key='affiliate_premium_reward_kobo';
    v_reward:=coalesce(v_reward,600000);
  elsif v_plan_code='tasker_starter_monthly' then
    select (value#>>'{}')::bigint into v_reward from public.platform_settings where key='affiliate_starter_reward_kobo';
    v_reward:=coalesce(v_reward,200000);
  else
    raise exception 'Referral reward requires a successfully activated Starter or Premium subscription.';
  end if;
  v_ledger:=public.credit_wallet(v_referral.referrer_id,'affiliate',v_reward,'affiliate_referral','referral',v_referral.id,
    'affiliate-referral:'||v_referral.id::text,'Direct referral reward for verified '||v_plan_code,auth.uid());
  update public.referrals set status='rewarded',qualified_at=coalesce(qualified_at,now()),rewarded_at=now() where id=v_referral.id;
  insert into public.earnings(user_id,wallet_type,source_type,source_id,amount_kobo,remaining_amount_kobo,status,approved_by,approved_at,ledger_id)
  values(v_referral.referrer_id,'affiliate','affiliate',v_referral.id,v_reward,v_reward,'available',auth.uid(),now(),v_ledger)
  on conflict(source_type,source_id,user_id) do update
  set status='available',remaining_amount_kobo=excluded.remaining_amount_kobo,ledger_id=excluded.ledger_id;
  return v_ledger;
end; $$;
grant execute on function public.qualify_referral(uuid) to service_role,authenticated;

-- Product feature allowance: Premium users receive five free placements per calendar month.
alter table public.products add column if not exists is_featured boolean not null default false;
alter table public.products add column if not exists featured_until timestamptz;
create or replace function public.feature_product_with_premium_allowance(p_product_id uuid)
returns integer language plpgsql security definer set search_path=public as $$
declare
  v_owner uuid;
  v_plan_code text;
  v_limit integer:=5;
  v_used integer;
begin
  if auth.uid() is null then raise exception 'Authentication required'; end if;
  select bp.owner_id into v_owner
  from public.products p
  join public.business_profiles bp on bp.id=p.business_id
  where p.id=p_product_id and p.status='published'
  for update of p;
  if v_owner is distinct from auth.uid() then raise exception 'You can only feature your own published products'; end if;
  select sp.code into v_plan_code
  from public.user_subscriptions us
  join public.subscription_plans sp on sp.id=us.plan_id
  where us.user_id=auth.uid() and us.status='active' and us.starts_at<=now() and us.ends_at>now()
  order by us.starts_at desc limit 1;
  if v_plan_code<>'tasker_premium_monthly' then
    raise exception 'Free featured product placements are available on the Premium plan only.';
  end if;
  select count(*) into v_used from public.premium_featured_product_usage
  where user_id=auth.uid() and usage_month=date_trunc('month',now())::date;
  if v_used>=v_limit then raise exception 'You have used all five free featured product placements for this month.'; end if;
  insert into public.premium_featured_product_usage(user_id,product_id,usage_month)
  values(auth.uid(),p_product_id,date_trunc('month',now())::date)
  on conflict(user_id,product_id,usage_month) do nothing;
  if not found then raise exception 'This product has already used a free featured placement this month.'; end if;
  update public.products set is_featured=true,featured_until=date_trunc('month',now())+interval '1 month',updated_at=now()
  where id=p_product_id;
  return greatest(0,v_limit-v_used-1);
end; $$;
revoke all on function public.feature_product_with_premium_allowance(uuid) from public,anon;
grant execute on function public.feature_product_with_premium_allowance(uuid) to authenticated;

commit;
