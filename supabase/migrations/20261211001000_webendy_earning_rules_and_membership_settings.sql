begin;

-- Centralise the agreed Webendy commercial settings. Amounts are stored in kobo.
insert into public.platform_settings(key,value,description) values
 ('affiliate_min_withdrawal_kobo','0','No minimum affiliate withdrawal; scheduled affiliate payout rules still apply.'),
 ('affiliate_starter_reward_kobo','200000','Direct referral commission after verified Starter subscription payment.'),
 ('affiliate_premium_reward_kobo','600000','Direct referral commission after verified Premium subscription payment.'),
 ('task_withdrawal_starter_min_kobo','235000','Starter task-wallet withdrawal minimum, shown only in authenticated withdrawal UI.'),
 ('task_withdrawal_premium_min_kobo','705000','Premium task-wallet withdrawal minimum, shown only in authenticated withdrawal UI.'),
 ('advertiser_task_pool_bps','7000','70% of funded campaign budget reserved for eligible task rewards.'),
 ('advertiser_platform_revenue_bps','3000','30% of funded campaign budget allocated to Webendy platform revenue.'),
 ('advertiser_charges_separate','true','VAT and payment processing fees are calculated separately from the 70/30 campaign allocation.'),
 ('premium_featured_products_monthly','5','Premium monthly free featured product placements. Unused monthly placements do not roll over.'),
 ('premium_hosting_status','"coming_soon"','Hosting/server benefit is not yet available and must not be presented as active.'),
 ('vtu_provider','"clubkonnect"','Selected VTU provider. API integration requires merchant credentials configured server-side.'),
 ('expired_subscription_withdrawal_plan','"last_successful_plan"','Previously earned task balance uses the last successfully paid subscription plan threshold after expiry.')
on conflict(key) do update set value=excluded.value,description=excluded.description,updated_at=now();

-- Ensure plan catalogue advertises the agreed included features without changing prices.
update public.subscription_plans
set features = coalesce(features,'{}'::jsonb) || jsonb_build_object(
 'online_store',true,
 'product_marketplace',true,
 'service_marketplace',true,
 'eligible_advertiser_tasks',true,
 'airtime_data_access',true,
 'invoice_receipts',true,
 'affiliate_programme',true,
 'separate_task_affiliate_wallets',true
)
where code='tasker_starter_monthly';

update public.subscription_plans
set features = coalesce(features,'{}'::jsonb) || jsonb_build_object(
 'online_store',true,
 'product_marketplace',true,
 'service_marketplace',true,
 'eligible_advertiser_tasks',true,
 'premium_task_categories',true,
 'airtime_data_access',true,
 'advanced_business_tools',true,
 'advanced_analytics',true,
 'advanced_invoice_receipts',true,
 'affiliate_programme',true,
 'separate_task_affiliate_wallets',true,
 'featured_products_monthly',5,
 'hosting_status','coming_soon'
)
where code='tasker_premium_monthly';

-- Premium featured placement usage ledger. Application RPCs should consume
-- these rows transactionally when a product is featured.
create table if not exists public.premium_featured_product_usage (
 id uuid primary key default gen_random_uuid(),
 user_id uuid not null references public.profiles(id) on delete cascade,
 product_id uuid not null references public.products(id) on delete cascade,
 usage_month date not null default date_trunc('month',now())::date,
 created_at timestamptz not null default now(),
 unique(user_id,product_id,usage_month)
);
alter table public.premium_featured_product_usage enable row level security;
drop policy if exists premium_featured_usage_owner_read on public.premium_featured_product_usage;
create policy premium_featured_usage_owner_read on public.premium_featured_product_usage
 for select to authenticated using(user_id=auth.uid() or public.has_role(array['super_admin','manager']::public.app_role[]));
grant select on public.premium_featured_product_usage to authenticated;

commit;
