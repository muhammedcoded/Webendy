-- Webendy production foundation
-- Run this migration once in Supabase SQL Editor (or use Supabase CLI migrations).
-- All monetary values are stored as integer kobo. Never accept client-supplied wallet balances.

begin;
create extension if not exists pgcrypto;

-- -----------------------------------------------------------------------------
-- ENUMS
-- -----------------------------------------------------------------------------
do $$ begin create type public.app_role as enum ('customer','tasker','advertiser','finance_admin','manager','support_admin','super_admin'); exception when duplicate_object then null; end $$;
do $$ begin create type public.account_status as enum ('active','suspended','closed','pending_verification'); exception when duplicate_object then null; end $$;
do $$ begin create type public.wallet_type as enum ('task','affiliate'); exception when duplicate_object then null; end $$;
do $$ begin create type public.ledger_direction as enum ('credit','debit'); exception when duplicate_object then null; end $$;
do $$ begin create type public.task_status as enum ('draft','published','paused','completed','cancelled'); exception when duplicate_object then null; end $$;
do $$ begin create type public.submission_status as enum ('in_progress','submitted','under_review','approved','rejected','cancelled'); exception when duplicate_object then null; end $$;
do $$ begin create type public.payout_status as enum ('pending','processing','paid','failed','cancelled','rejected'); exception when duplicate_object then null; end $$;
do $$ begin create type public.payment_status as enum ('initialized','pending','success','failed','abandoned','refunded','partially_refunded'); exception when duplicate_object then null; end $$;
do $$ begin create type public.campaign_status as enum ('draft','pending_payment','pending_review','scheduled','running','paused','completed','rejected','cancelled'); exception when duplicate_object then null; end $$;
do $$ begin create type public.subscription_status as enum ('pending','active','past_due','expired','cancelled'); exception when duplicate_object then null; end $$;

-- -----------------------------------------------------------------------------
-- IDENTITY, PROFILES, ROLES, AUDIT
-- -----------------------------------------------------------------------------
create table if not exists public.profiles (
  id uuid primary key references auth.users(id) on delete cascade,
  email text not null,
  username text not null unique,
  full_name text not null default '',
  phone text,
  primary_role public.app_role not null default 'tasker',
  account_status public.account_status not null default 'pending_verification',
  avatar_url text,
  country_code text default 'NG',
  referred_by uuid references public.profiles(id) on delete set null,
  email_verified_at timestamptz,
  created_at timestamptz not null default now(),
  updated_at timestamptz not null default now(),
  constraint profiles_username_format check (username ~ '^[a-zA-Z0-9_]{3,24}$')
);
create unique index if not exists profiles_email_lower_uq on public.profiles (lower(email));

create table if not exists public.user_roles (
  id uuid primary key default gen_random_uuid(),
  user_id uuid not null references public.profiles(id) on delete cascade,
  role public.app_role not null,
  assigned_by uuid references public.profiles(id) on delete set null,
  created_at timestamptz not null default now(),
  unique(user_id, role)
);

create table if not exists public.audit_logs (
  id uuid primary key default gen_random_uuid(),
  actor_id uuid references public.profiles(id) on delete set null,
  action text not null,
  entity_type text not null,
  entity_id text,
  before_data jsonb,
  after_data jsonb,
  ip_address inet,
  user_agent text,
  created_at timestamptz not null default now()
);

create or replace function public.has_role(required_roles public.app_role[])
returns boolean language sql stable security definer set search_path = public as $$
  select exists(select 1 from public.user_roles ur where ur.user_id = auth.uid() and ur.role = any(required_roles))
     or exists(select 1 from public.profiles p where p.id = auth.uid() and p.primary_role = any(required_roles));
$$;

create or replace function public.is_staff()
returns boolean language sql stable security definer set search_path = public as $$
  select public.has_role(array['finance_admin','manager','support_admin','super_admin']::public.app_role[]);
$$;

create or replace function public.touch_updated_at()
returns trigger language plpgsql as $$ begin new.updated_at = now(); return new; end; $$;
drop trigger if exists profiles_touch_updated_at on public.profiles;
create trigger profiles_touch_updated_at before update on public.profiles for each row execute function public.touch_updated_at();

-- Public registration may create tasker/customer or advertiser only. Staff roles are never read from metadata.
create or replace function public.handle_new_auth_user()
returns trigger language plpgsql security definer set search_path = public as $$
declare requested_role text; safe_role public.app_role; requested_username text; referral_name text; referrer uuid;
begin
  requested_role := coalesce(new.raw_user_meta_data->>'role','tasker');
  safe_role := case when requested_role = 'advertiser' then 'advertiser'::public.app_role else 'tasker'::public.app_role end;
  requested_username := lower(regexp_replace(coalesce(new.raw_user_meta_data->>'username','user_' || substr(new.id::text,1,8)), '[^a-zA-Z0-9_]', '', 'g'));
  if length(requested_username) < 3 then requested_username := 'user_' || substr(new.id::text,1,8); end if;
  if length(requested_username) > 24 then requested_username := substr(requested_username,1,24); end if;
  referral_name := lower(regexp_replace(coalesce(new.raw_user_meta_data->>'referral_username',''), '^@', ''));
  if referral_name <> '' then select id into referrer from public.profiles where lower(username)=referral_name; end if;
  insert into public.profiles(id,email,username,full_name,phone,primary_role,account_status,referred_by,email_verified_at)
  values(new.id,lower(new.email),requested_username,coalesce(new.raw_user_meta_data->>'full_name',''),new.raw_user_meta_data->>'phone',safe_role,
    case when new.email_confirmed_at is null then 'pending_verification'::public.account_status else 'active'::public.account_status end,
    referrer,new.email_confirmed_at)
  on conflict (id) do nothing;
  insert into public.user_roles(user_id,role) values(new.id,safe_role) on conflict do nothing;
  if referrer is not null and referrer <> new.id then
    insert into public.referrals(referrer_id,referred_user_id,referral_code,status)
    values(referrer,new.id,(select username from public.profiles where id=referrer),'pending') on conflict (referred_user_id) do nothing;
  end if;
  return new;
end; $$;
drop trigger if exists on_auth_user_created_webendy on auth.users;
create trigger on_auth_user_created_webendy after insert on auth.users for each row execute procedure public.handle_new_auth_user();

-- -----------------------------------------------------------------------------
-- PLATFORM CONFIGURATION AND CATALOG
-- -----------------------------------------------------------------------------
create table if not exists public.platform_settings (
  key text primary key,
  value jsonb not null,
  description text,
  updated_by uuid references public.profiles(id),
  updated_at timestamptz not null default now()
);
insert into public.platform_settings(key,value,description) values
 ('affiliate_reward_kobo','200000','Referral reward: ₦2,000, credited only after qualification.'),
 ('affiliate_min_withdrawal_kobo','600000','Minimum affiliate wallet withdrawal: ₦6,000.'),
 ('task_earnings_cap_kobo','650000','Configured task earnings cap: ₦6,500. Enforcement period must be selected before enforcing.'),
 ('task_earnings_cap_period','"needs_admin_configuration"','Do not enforce the ₦6,500 cap until its period/scope is confirmed.'),
 ('affiliate_payout_day','"tuesday"','Affiliate-only payout run day.'),
 ('combined_payout_day','"friday"','Task plus affiliate payout run day.'),
 ('withdrawal_triggers_per_week', '1','Maximum withdrawal trigger per user in each weekly cycle.'),
 ('advertiser_platform_fee_bps','500','Advertiser platform fee: 5%.'),
 ('vat_bps','750','VAT: 7.5%, applied according to configured invoice rules.'),
 ('currency','"NGN"','Platform settlement currency.'),
 ('tasker_starter_monthly_kobo','500000','Starter membership: ₦5,000 monthly.'),
 ('tasker_premium_monthly_kobo','1000000','Premium membership: ₦10,000 monthly.')
on conflict(key) do nothing;

create table if not exists public.task_catalog (
  id uuid primary key default gen_random_uuid(),
  category text not null,
  platform text not null,
  task_type text not null unique,
  title text not null,
  description text,
  advertiser_price_kobo bigint not null check(advertiser_price_kobo >= 0),
  tasker_reward_kobo bigint not null check(tasker_reward_kobo >= 0),
  min_quantity integer not null default 1,
  max_quantity integer,
  requirements jsonb not null default '{}'::jsonb,
  active boolean not null default true,
  created_at timestamptz not null default now(),
  updated_at timestamptz not null default now()
);

-- Advertiser starting rates taken from the approved task selection UI. Rewards are intentionally configurable separately.
insert into public.task_catalog(category,platform,task_type,title,advertiser_price_kobo,tasker_reward_kobo) values
 ('Social Media','Instagram','instagram_follow','Instagram Follow',12000,0),
 ('Social Media','Instagram','instagram_like','Instagram Like',8000,0),
 ('Social Media','Instagram','instagram_comment','Instagram Comment',15000,0),
 ('Social Media','Instagram','instagram_story_views','Instagram Story Views',10000,0),
 ('Social Media','Instagram','instagram_reels_views','Instagram Reels Views',9000,0),
 ('Video','YouTube','youtube_views','YouTube Views',20000,0),
 ('Video','YouTube','youtube_subscribers','YouTube Subscribers',30000,0),
 ('Video','YouTube','youtube_likes','YouTube Likes',12000,0),
 ('Video','YouTube','youtube_watch_hours','YouTube Watch Hours',60000,0),
 ('Video','YouTube','youtube_comments','YouTube Comments',15000,0),
 ('Website Traffic','Website','landing_page_traffic','Website / Landing Page Traffic',20000,0),
 ('Website Traffic','Website','blog_views','Blog Views',15000,0),
 ('Engagement','Website','website_signups','Website Sign Ups',30000,0),
 ('Engagement','Website','website_clicks','Website Clicks',10000,0),
 ('Engagement','Website','website_time_on_site','Website Time on Site',25000,0),
 ('Social Media','Facebook','facebook_page_likes','Facebook Page Likes',12000,0),
 ('Social Media','Facebook','facebook_post_engagement','Facebook Post Engagement',10000,0),
 ('Video','TikTok','tiktok_views','TikTok Views',15000,0),
 ('Social Media','TikTok','tiktok_followers','TikTok Followers',25000,0),
 ('Social Media','TikTok','tiktok_likes','TikTok Likes',12000,0),
 ('Social Media','TikTok','tiktok_comments','TikTok Comments',12000,0),
 ('Social Media','X','x_followers','Twitter (X) Followers',20000,0),
 ('Social Media','X','x_retweets','Twitter (X) Retweets',10000,0),
 ('Music & Audio','Spotify','spotify_streams','Spotify Streams',25000,0),
 ('Apps','Mobile','app_installs','App Installs',30000,0)
on conflict(task_type) do nothing;

-- -----------------------------------------------------------------------------
-- TASKER SUBSCRIPTIONS
-- -----------------------------------------------------------------------------
create table if not exists public.subscription_plans (
  id uuid primary key default gen_random_uuid(),
  code text not null unique,
  name text not null,
  amount_kobo bigint not null check(amount_kobo >= 0),
  interval_unit text not null default 'month' check(interval_unit in ('month','year')),
  product_limit integer,
  features jsonb not null default '{}'::jsonb,
  active boolean not null default true,
  created_at timestamptz not null default now()
);
insert into public.subscription_plans(code,name,amount_kobo,interval_unit,product_limit,features) values
 ('tasker_starter_monthly','Starter Tasker / Online Shop Space',500000,'month',20,'{"eligible_tasks":true,"affiliate_earnings":true,"basic_shop_customisation":true}'::jsonb),
 ('tasker_premium_monthly','Premium Tasker / Online Shop Space',1000000,'month',null,'{"eligible_tasks":true,"premium_tasks":true,"affiliate_earnings":true,"advanced_shop_customisation":true}'::jsonb)
on conflict(code) do nothing;

create table if not exists public.user_subscriptions (
  id uuid primary key default gen_random_uuid(),
  user_id uuid not null references public.profiles(id) on delete cascade,
  plan_id uuid not null references public.subscription_plans(id),
  status public.subscription_status not null default 'pending',
  amount_kobo bigint not null check(amount_kobo >= 0),
  starts_at timestamptz,
  ends_at timestamptz,
  paystack_customer_code text,
  paystack_subscription_code text,
  created_at timestamptz not null default now(),
  updated_at timestamptz not null default now()
);
create index if not exists user_subscriptions_user_status_idx on public.user_subscriptions(user_id,status,ends_at desc);

-- -----------------------------------------------------------------------------
-- ADVERTISER CAMPAIGNS AND ORDERS
-- -----------------------------------------------------------------------------
create table if not exists public.campaigns (
  id uuid primary key default gen_random_uuid(),
  advertiser_id uuid not null references public.profiles(id),
  campaign_name text not null,
  status public.campaign_status not null default 'draft',
  budget_kobo bigint not null default 0 check(budget_kobo >= 0),
  platform_fee_kobo bigint not null default 0 check(platform_fee_kobo >= 0),
  vat_kobo bigint not null default 0 check(vat_kobo >= 0),
  total_due_kobo bigint not null default 0 check(total_due_kobo >= 0),
  starts_at timestamptz,
  ends_at timestamptz,
  targeting jsonb not null default '{}'::jsonb,
  additional_requirements text,
  created_at timestamptz not null default now(),
  updated_at timestamptz not null default now(),
  constraint campaigns_valid_dates check(ends_at is null or starts_at is null or ends_at > starts_at)
);
create index if not exists campaigns_advertiser_idx on public.campaigns(advertiser_id,created_at desc);

create table if not exists public.campaign_tasks (
  id uuid primary key default gen_random_uuid(),
  campaign_id uuid not null references public.campaigns(id) on delete cascade,
  catalog_task_id uuid not null references public.task_catalog(id),
  title text not null,
  task_instructions text,
  destination_url text,
  required_quantity integer not null check(required_quantity > 0),
  approved_quantity integer not null default 0 check(approved_quantity >= 0),
  advertiser_unit_price_kobo bigint not null check(advertiser_unit_price_kobo >= 0),
  tasker_reward_kobo bigint not null check(tasker_reward_kobo >= 0),
  status public.task_status not null default 'draft',
  created_at timestamptz not null default now(),
  updated_at timestamptz not null default now()
);

create table if not exists public.campaign_orders (
  id uuid primary key default gen_random_uuid(),
  campaign_id uuid not null references public.campaigns(id) on delete cascade,
  advertiser_id uuid not null references public.profiles(id),
  order_number text not null unique,
  subtotal_kobo bigint not null,
  platform_fee_kobo bigint not null,
  vat_kobo bigint not null,
  total_kobo bigint not null,
  payment_status public.payment_status not null default 'initialized',
  created_at timestamptz not null default now()
);

-- -----------------------------------------------------------------------------
-- TASK ASSIGNMENT, SUBMISSION AND VERIFICATION
-- -----------------------------------------------------------------------------
create table if not exists public.task_assignments (
  id uuid primary key default gen_random_uuid(),
  campaign_task_id uuid not null references public.campaign_tasks(id),
  tasker_id uuid not null references public.profiles(id),
  status public.submission_status not null default 'in_progress',
  accepted_at timestamptz not null default now(),
  submitted_at timestamptz,
  reviewed_at timestamptz,
  reviewed_by uuid references public.profiles(id),
  proof_text text,
  proof_url text,
  reviewer_note text,
  reward_kobo bigint not null check(reward_kobo >= 0),
  created_at timestamptz not null default now(),
  updated_at timestamptz not null default now(),
  unique(campaign_task_id,tasker_id)
);
create index if not exists task_assignments_tasker_status_idx on public.task_assignments(tasker_id,status,created_at desc);

-- -----------------------------------------------------------------------------
-- REFERRALS, WALLETS, LEDGER, EARNINGS, BANKS AND WITHDRAWALS
-- -----------------------------------------------------------------------------
create table if not exists public.referrals (
  id uuid primary key default gen_random_uuid(),
  referrer_id uuid not null references public.profiles(id),
  referred_user_id uuid not null unique references public.profiles(id),
  referral_code text not null,
  status text not null default 'pending' check(status in ('pending','qualified','rewarded','reversed','invalid')),
  qualified_at timestamptz,
  rewarded_at timestamptz,
  created_at timestamptz not null default now(),
  check(referrer_id <> referred_user_id)
);

create table if not exists public.wallets (
  id uuid primary key default gen_random_uuid(),
  user_id uuid not null references public.profiles(id) on delete cascade,
  wallet_type public.wallet_type not null,
  balance_kobo bigint not null default 0 check(balance_kobo >= 0),
  pending_kobo bigint not null default 0 check(pending_kobo >= 0),
  updated_at timestamptz not null default now(),
  unique(user_id,wallet_type)
);

create table if not exists public.wallet_ledger (
  id uuid primary key default gen_random_uuid(),
  wallet_id uuid not null references public.wallets(id),
  user_id uuid not null references public.profiles(id),
  wallet_type public.wallet_type not null,
  direction public.ledger_direction not null,
  amount_kobo bigint not null check(amount_kobo > 0),
  balance_after_kobo bigint not null check(balance_after_kobo >= 0),
  transaction_type text not null,
  reference_type text,
  reference_id uuid,
  idempotency_key text not null unique,
  description text,
  created_by uuid references public.profiles(id),
  created_at timestamptz not null default now()
);
create index if not exists wallet_ledger_user_created_idx on public.wallet_ledger(user_id,created_at desc);

create table if not exists public.earnings (
  id uuid primary key default gen_random_uuid(),
  user_id uuid not null references public.profiles(id),
  wallet_type public.wallet_type not null,
  source_type text not null check(source_type in ('task','affiliate','adjustment','bonus')),
  source_id uuid,
  amount_kobo bigint not null check(amount_kobo > 0),
  status text not null default 'pending' check(status in ('pending','available','paid','reversed')),
  approved_by uuid references public.profiles(id),
  approved_at timestamptz,
  ledger_id uuid references public.wallet_ledger(id),
  created_at timestamptz not null default now(),
  unique(source_type,source_id,user_id)
);

create table if not exists public.bank_accounts (
  id uuid primary key default gen_random_uuid(),
  user_id uuid not null references public.profiles(id) on delete cascade,
  bank_code text not null,
  bank_name text not null,
  account_number_encrypted text not null,
  account_number_last4 text not null,
  account_name text,
  recipient_code text,
  verification_status text not null default 'pending' check(verification_status in ('pending','verified','failed','flagged')),
  is_default boolean not null default false,
  verified_at timestamptz,
  created_at timestamptz not null default now(),
  updated_at timestamptz not null default now()
);
create index if not exists bank_accounts_user_idx on public.bank_accounts(user_id);

create table if not exists public.withdrawal_requests (
  id uuid primary key default gen_random_uuid(),
  payout_reference text not null unique,
  user_id uuid not null references public.profiles(id),
  wallet_type public.wallet_type not null,
  bank_account_id uuid not null references public.bank_accounts(id),
  amount_kobo bigint not null check(amount_kobo > 0),
  status public.payout_status not null default 'pending',
  scheduled_for date,
  paystack_transfer_code text,
  transfer_reference text,
  failure_reason text,
  requested_at timestamptz not null default now(),
  processed_at timestamptz,
  processed_by uuid references public.profiles(id),
  updated_at timestamptz not null default now()
);
create index if not exists withdrawal_requests_status_idx on public.withdrawal_requests(status,requested_at desc);
create index if not exists withdrawal_requests_user_idx on public.withdrawal_requests(user_id,requested_at desc);

-- Wallets are created automatically for every account. Only trusted database functions can change balances.
create or replace function public.create_user_wallets()
returns trigger language plpgsql security definer set search_path = public as $$
begin
  insert into public.wallets(user_id,wallet_type) values(new.id,'task'),(new.id,'affiliate') on conflict do nothing;
  return new;
end; $$;
drop trigger if exists create_wallets_for_profile on public.profiles;
create trigger create_wallets_for_profile after insert on public.profiles for each row execute procedure public.create_user_wallets();

create or replace function public.credit_wallet(
  p_user_id uuid, p_wallet_type public.wallet_type, p_amount_kobo bigint,
  p_transaction_type text, p_reference_type text, p_reference_id uuid,
  p_idempotency_key text, p_description text, p_created_by uuid default null
) returns uuid language plpgsql security definer set search_path = public as $$
declare v_wallet public.wallets; v_ledger_id uuid;
begin
  if p_amount_kobo <= 0 then raise exception 'Credit amount must be positive'; end if;
  insert into public.wallets(user_id,wallet_type) values(p_user_id,p_wallet_type) on conflict(user_id,wallet_type) do nothing;
  select * into v_wallet from public.wallets where user_id=p_user_id and wallet_type=p_wallet_type for update;
  if exists(select 1 from public.wallet_ledger where idempotency_key=p_idempotency_key) then
    select id into v_ledger_id from public.wallet_ledger where idempotency_key=p_idempotency_key;
    return v_ledger_id;
  end if;
  update public.wallets set balance_kobo=balance_kobo+p_amount_kobo,updated_at=now() where id=v_wallet.id returning * into v_wallet;
  insert into public.wallet_ledger(wallet_id,user_id,wallet_type,direction,amount_kobo,balance_after_kobo,transaction_type,reference_type,reference_id,idempotency_key,description,created_by)
  values(v_wallet.id,p_user_id,p_wallet_type,'credit',p_amount_kobo,v_wallet.balance_kobo,p_transaction_type,p_reference_type,p_reference_id,p_idempotency_key,p_description,p_created_by)
  returning id into v_ledger_id;
  return v_ledger_id;
end; $$;

create or replace function public.debit_wallet(
  p_user_id uuid, p_wallet_type public.wallet_type, p_amount_kobo bigint,
  p_transaction_type text, p_reference_type text, p_reference_id uuid,
  p_idempotency_key text, p_description text, p_created_by uuid default null
) returns uuid language plpgsql security definer set search_path = public as $$
declare v_wallet public.wallets; v_ledger_id uuid;
begin
  if p_amount_kobo <= 0 then raise exception 'Debit amount must be positive'; end if;
  select * into v_wallet from public.wallets where user_id=p_user_id and wallet_type=p_wallet_type for update;
  if not found then raise exception 'Wallet not found'; end if;
  if exists(select 1 from public.wallet_ledger where idempotency_key=p_idempotency_key) then
    select id into v_ledger_id from public.wallet_ledger where idempotency_key=p_idempotency_key;
    return v_ledger_id;
  end if;
  if v_wallet.balance_kobo < p_amount_kobo then raise exception 'Insufficient wallet balance'; end if;
  update public.wallets set balance_kobo=balance_kobo-p_amount_kobo,updated_at=now() where id=v_wallet.id returning * into v_wallet;
  insert into public.wallet_ledger(wallet_id,user_id,wallet_type,direction,amount_kobo,balance_after_kobo,transaction_type,reference_type,reference_id,idempotency_key,description,created_by)
  values(v_wallet.id,p_user_id,p_wallet_type,'debit',p_amount_kobo,v_wallet.balance_kobo,p_transaction_type,p_reference_type,p_reference_id,p_idempotency_key,p_description,p_created_by)
  returning id into v_ledger_id;
  return v_ledger_id;
end; $$;

-- Task approval and reward credit happen in one transaction. Repeated approval cannot pay twice.
create or replace function public.approve_task_submission(p_assignment_id uuid,p_reviewer_note text default null)
returns uuid language plpgsql security definer set search_path = public as $$
declare v_assignment public.task_assignments; v_ledger_id uuid; v_earning_id uuid;
begin
  if not public.has_role(array['super_admin','manager','support_admin']::public.app_role[]) then raise exception 'Not authorised to approve task submissions'; end if;
  select * into v_assignment from public.task_assignments where id=p_assignment_id for update;
  if not found then raise exception 'Task submission not found'; end if;
  if v_assignment.status='approved' then
    select ledger_id into v_ledger_id from public.earnings where source_type='task' and source_id=p_assignment_id and user_id=v_assignment.tasker_id;
    return v_ledger_id;
  end if;
  if v_assignment.status not in ('submitted','under_review') then raise exception 'Submission is not awaiting review'; end if;
  update public.task_assignments set status='approved',reviewed_at=now(),reviewed_by=auth.uid(),reviewer_note=p_reviewer_note,updated_at=now() where id=p_assignment_id;
  v_ledger_id := public.credit_wallet(v_assignment.tasker_id,'task',v_assignment.reward_kobo,'task_reward','task_assignment',p_assignment_id,'task-reward:'||p_assignment_id::text,'Approved task reward',auth.uid());
  insert into public.earnings(user_id,wallet_type,source_type,source_id,amount_kobo,status,approved_by,approved_at,ledger_id)
  values(v_assignment.tasker_id,'task','task',p_assignment_id,v_assignment.reward_kobo,'available',auth.uid(),now(),v_ledger_id)
  on conflict(source_type,source_id,user_id) do update set status='available',ledger_id=excluded.ledger_id;
  update public.campaign_tasks set approved_quantity=approved_quantity+1,updated_at=now() where id=v_assignment.campaign_task_id;
  return v_ledger_id;
end; $$;

create or replace function public.reject_task_submission(p_assignment_id uuid,p_reason text)
returns void language plpgsql security definer set search_path = public as $$
begin
  if not public.has_role(array['super_admin','manager','support_admin']::public.app_role[]) then raise exception 'Not authorised to reject task submissions'; end if;
  update public.task_assignments set status='rejected',reviewed_at=now(),reviewed_by=auth.uid(),reviewer_note=p_reason,updated_at=now()
  where id=p_assignment_id and status in ('submitted','under_review');
  if not found then raise exception 'Submission not found or not awaiting review'; end if;
end; $$;

-- Withdrawal requests reserve/deduct funds atomically and enforce a single request per user/week.
create or replace function public.request_withdrawal(p_wallet_type public.wallet_type,p_amount_kobo bigint,p_bank_account_id uuid,p_idempotency_key text)
returns uuid language plpgsql security definer set search_path = public as $$
declare v_user uuid := auth.uid(); v_bank public.bank_accounts; v_wallet public.wallets; v_id uuid; v_reference text; v_day int; v_scheduled date; v_min bigint;
begin
  if v_user is null then raise exception 'Authentication required'; end if;
  if p_amount_kobo <= 0 then raise exception 'Withdrawal amount must be positive'; end if;
  select * into v_bank from public.bank_accounts where id=p_bank_account_id and user_id=v_user and verification_status='verified';
  if not found then raise exception 'Select a verified bank account'; end if;
  if p_wallet_type='affiliate' then
    select (value#>>'{}')::bigint into v_min from public.platform_settings where key='affiliate_min_withdrawal_kobo';
    if p_amount_kobo < coalesce(v_min,600000) then raise exception 'Affiliate withdrawal minimum is ₦6,000'; end if;
  end if;
  if exists(select 1 from public.withdrawal_requests where user_id=v_user and requested_at >= date_trunc('week',now()) and requested_at < date_trunc('week',now()) + interval '7 days' and status not in ('failed','cancelled','rejected')) then
    raise exception 'Only one withdrawal request is allowed per weekly cycle';
  end if;
  select * into v_wallet from public.wallets where user_id=v_user and wallet_type=p_wallet_type for update;
  if not found or v_wallet.balance_kobo < p_amount_kobo then raise exception 'Insufficient available balance'; end if;
  v_day := extract(isodow from now());
  if p_wallet_type='affiliate' and v_day <= 2 then v_scheduled := current_date + (2-v_day);
  elsif p_wallet_type='affiliate' then v_scheduled := current_date + (9-v_day);
  elsif v_day <= 5 then v_scheduled := current_date + (5-v_day);
  else v_scheduled := current_date + (12-v_day); end if;
  v_reference := 'WD-'||to_char(now(),'YYMMDD')||'-'||upper(substr(replace(gen_random_uuid()::text,'-',''),1,8));
  update public.wallets set balance_kobo=balance_kobo-p_amount_kobo,updated_at=now() where id=v_wallet.id returning * into v_wallet;
  insert into public.withdrawal_requests(payout_reference,user_id,wallet_type,bank_account_id,amount_kobo,status,scheduled_for)
  values(v_reference,v_user,p_wallet_type,p_bank_account_id,p_amount_kobo,'pending',v_scheduled) returning id into v_id;
  insert into public.wallet_ledger(wallet_id,user_id,wallet_type,direction,amount_kobo,balance_after_kobo,transaction_type,reference_type,reference_id,idempotency_key,description)
  values(v_wallet.id,v_user,p_wallet_type,'debit',p_amount_kobo,v_wallet.balance_kobo,'withdrawal_reserve','withdrawal',v_id,'withdrawal:'||p_idempotency_key,'Withdrawal request reserved pending payout');
  return v_id;
end; $$;

create or replace function public.update_withdrawal_status(p_withdrawal_id uuid,p_status public.payout_status,p_transfer_reference text default null,p_failure_reason text default null)
returns void language plpgsql security definer set search_path = public as $$
declare v_request public.withdrawal_requests; v_wallet public.wallets;
begin
  if not public.has_role(array['finance_admin','super_admin']::public.app_role[]) then raise exception 'Not authorised to process payouts'; end if;
  select * into v_request from public.withdrawal_requests where id=p_withdrawal_id for update;
  if not found then raise exception 'Payout request not found'; end if;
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

-- Qualify referral and issue its reward once. Call only after the referred account completes the configured qualifying event.
create or replace function public.qualify_referral(p_referred_user_id uuid)
returns uuid language plpgsql security definer set search_path = public as $$
declare v_referral public.referrals; v_reward bigint; v_ledger uuid;
begin
  if not public.has_role(array['finance_admin','super_admin','manager']::public.app_role[]) then raise exception 'Not authorised to qualify referrals'; end if;
  select * into v_referral from public.referrals where referred_user_id=p_referred_user_id for update;
  if not found then raise exception 'Referral not found'; end if;
  if v_referral.status='rewarded' then select id into v_ledger from public.wallet_ledger where idempotency_key='affiliate-referral:'||v_referral.id::text; return v_ledger; end if;
  select (value#>>'{}')::bigint into v_reward from public.platform_settings where key='affiliate_reward_kobo';
  v_ledger := public.credit_wallet(v_referral.referrer_id,'affiliate',coalesce(v_reward,200000),'affiliate_referral','referral',v_referral.id,'affiliate-referral:'||v_referral.id::text,'Qualified referral reward',auth.uid());
  update public.referrals set status='rewarded',qualified_at=coalesce(qualified_at,now()),rewarded_at=now() where id=v_referral.id;
  insert into public.earnings(user_id,wallet_type,source_type,source_id,amount_kobo,status,approved_by,approved_at,ledger_id)
  values(v_referral.referrer_id,'affiliate','affiliate',v_referral.id,coalesce(v_reward,200000),'available',auth.uid(),now(),v_ledger)
  on conflict(source_type,source_id,user_id) do update set status='available',ledger_id=excluded.ledger_id;
  return v_ledger;
end; $$;

-- -----------------------------------------------------------------------------
-- PAYMENTS, WEBHOOK IDEMPOTENCY, REFUNDS
-- -----------------------------------------------------------------------------
create table if not exists public.payment_transactions (
  id uuid primary key default gen_random_uuid(),
  user_id uuid not null references public.profiles(id),
  purpose text not null check(purpose in ('campaign','subscription','wallet_funding','other')),
  related_id uuid,
  amount_kobo bigint not null check(amount_kobo > 0),
  currency text not null default 'NGN',
  status public.payment_status not null default 'initialized',
  provider text not null default 'paystack',
  provider_reference text not null unique,
  provider_transaction_id text,
  authorization_url text,
  paid_at timestamptz,
  raw_response jsonb,
  created_at timestamptz not null default now(),
  updated_at timestamptz not null default now()
);
create index if not exists payment_transactions_user_idx on public.payment_transactions(user_id,created_at desc);

create table if not exists public.payment_webhook_events (
  id uuid primary key default gen_random_uuid(),
  provider text not null,
  event_key text not null,
  event_type text not null,
  payload jsonb not null,
  processed_at timestamptz,
  processing_error text,
  received_at timestamptz not null default now(),
  unique(provider,event_key)
);

create table if not exists public.refunds (
  id uuid primary key default gen_random_uuid(),
  payment_transaction_id uuid not null references public.payment_transactions(id),
  requested_by uuid not null references public.profiles(id),
  amount_kobo bigint not null check(amount_kobo > 0),
  reason text not null,
  status text not null default 'requested' check(status in ('requested','under_review','approved','rejected','processing','refunded','failed')),
  provider_reference text,
  reviewed_by uuid references public.profiles(id),
  reviewed_at timestamptz,
  created_at timestamptz not null default now()
);

-- -----------------------------------------------------------------------------
-- SHOPS, PRODUCTS, MESSAGING, NEWS, SUPPORT, NOTIFICATIONS
-- -----------------------------------------------------------------------------
create table if not exists public.business_profiles (
  id uuid primary key default gen_random_uuid(),
  owner_id uuid not null unique references public.profiles(id) on delete cascade,
  business_name text not null,
  slug text not null unique,
  description text,
  logo_url text,
  whatsapp_number text,
  website_url text,
  location text,
  status text not null default 'draft' check(status in ('draft','published','suspended')),
  created_at timestamptz not null default now(),
  updated_at timestamptz not null default now()
);
create table if not exists public.products (
  id uuid primary key default gen_random_uuid(),
  business_id uuid not null references public.business_profiles(id) on delete cascade,
  name text not null,
  description text,
  price_kobo bigint check(price_kobo is null or price_kobo >= 0),
  image_urls text[] not null default '{}',
  status text not null default 'draft' check(status in ('draft','published','archived')),
  created_at timestamptz not null default now(),
  updated_at timestamptz not null default now()
);
create table if not exists public.conversations (
  id uuid primary key default gen_random_uuid(),
  created_at timestamptz not null default now(),
  updated_at timestamptz not null default now()
);
create table if not exists public.conversation_members (
  conversation_id uuid not null references public.conversations(id) on delete cascade,
  user_id uuid not null references public.profiles(id) on delete cascade,
  last_read_at timestamptz,
  primary key(conversation_id,user_id)
);
create table if not exists public.messages (
  id uuid primary key default gen_random_uuid(),
  conversation_id uuid not null references public.conversations(id) on delete cascade,
  sender_id uuid not null references public.profiles(id),
  body text not null,
  attachment_url text,
  created_at timestamptz not null default now()
);
create table if not exists public.news_posts (
  id uuid primary key default gen_random_uuid(),
  author_id uuid references public.profiles(id),
  title text not null,
  slug text not null unique,
  excerpt text,
  body text not null,
  category text,
  cover_image_url text,
  status text not null default 'draft' check(status in ('draft','published','archived')),
  published_at timestamptz,
  created_at timestamptz not null default now(),
  updated_at timestamptz not null default now()
);
create table if not exists public.support_tickets (
  id uuid primary key default gen_random_uuid(),
  ticket_number text not null unique,
  user_id uuid not null references public.profiles(id),
  subject text not null,
  category text,
  priority text not null default 'normal' check(priority in ('low','normal','high','urgent')),
  status text not null default 'open' check(status in ('open','in_progress','waiting_user','resolved','closed')),
  assigned_to uuid references public.profiles(id),
  created_at timestamptz not null default now(),
  updated_at timestamptz not null default now()
);
create table if not exists public.support_messages (
  id uuid primary key default gen_random_uuid(),
  ticket_id uuid not null references public.support_tickets(id) on delete cascade,
  sender_id uuid not null references public.profiles(id),
  body text not null,
  created_at timestamptz not null default now()
);
create table if not exists public.notifications (
  id uuid primary key default gen_random_uuid(),
  user_id uuid not null references public.profiles(id) on delete cascade,
  title text not null,
  body text not null,
  category text not null default 'general',
  read_at timestamptz,
  created_at timestamptz not null default now()
);

-- -----------------------------------------------------------------------------
-- ROW LEVEL SECURITY
-- -----------------------------------------------------------------------------
alter table public.profiles enable row level security;
alter table public.user_roles enable row level security;
alter table public.audit_logs enable row level security;
alter table public.platform_settings enable row level security;
alter table public.task_catalog enable row level security;
alter table public.subscription_plans enable row level security;
alter table public.user_subscriptions enable row level security;
alter table public.campaigns enable row level security;
alter table public.campaign_tasks enable row level security;
alter table public.campaign_orders enable row level security;
alter table public.task_assignments enable row level security;
alter table public.referrals enable row level security;
alter table public.wallets enable row level security;
alter table public.wallet_ledger enable row level security;
alter table public.earnings enable row level security;
alter table public.bank_accounts enable row level security;
alter table public.withdrawal_requests enable row level security;
alter table public.payment_transactions enable row level security;
alter table public.payment_webhook_events enable row level security;
alter table public.refunds enable row level security;
alter table public.business_profiles enable row level security;
alter table public.products enable row level security;
alter table public.conversations enable row level security;
alter table public.conversation_members enable row level security;
alter table public.messages enable row level security;
alter table public.news_posts enable row level security;
alter table public.support_tickets enable row level security;
alter table public.support_messages enable row level security;
alter table public.notifications enable row level security;

-- Profiles: users can read/update their own non-sensitive profile fields. Staff can read all profiles.
create policy profiles_select_self_or_staff on public.profiles for select using (id=auth.uid() or public.is_staff());
create policy profiles_update_self_or_admin on public.profiles for update using (id=auth.uid() or public.has_role(array['super_admin']::public.app_role[])) with check (id=auth.uid() or public.has_role(array['super_admin']::public.app_role[]));
create policy user_roles_select_self_or_admin on public.user_roles for select using (user_id=auth.uid() or public.has_role(array['super_admin']::public.app_role[]));
create policy user_roles_admin_manage on public.user_roles for all using (public.has_role(array['super_admin']::public.app_role[])) with check (public.has_role(array['super_admin']::public.app_role[]));
create policy audit_logs_staff_read on public.audit_logs for select using (public.has_role(array['super_admin','finance_admin','manager']::public.app_role[]));
create policy platform_settings_read on public.platform_settings for select using (auth.uid() is not null);
create policy platform_settings_super_admin on public.platform_settings for all using (public.has_role(array['super_admin']::public.app_role[])) with check (public.has_role(array['super_admin']::public.app_role[]));
create policy task_catalog_read_active on public.task_catalog for select using (active or public.is_staff());
create policy task_catalog_staff_manage on public.task_catalog for all using (public.has_role(array['super_admin','manager']::public.app_role[])) with check (public.has_role(array['super_admin','manager']::public.app_role[]));
create policy subscription_plans_read on public.subscription_plans for select using (active or public.is_staff());
create policy subscription_plans_admin_manage on public.subscription_plans for all using (public.has_role(array['super_admin']::public.app_role[])) with check (public.has_role(array['super_admin']::public.app_role[]));
create policy subscriptions_read_owner_or_staff on public.user_subscriptions for select using (user_id=auth.uid() or public.is_staff());
create policy campaigns_read_owner_or_staff on public.campaigns for select using (advertiser_id=auth.uid() or public.is_staff());
create policy campaigns_insert_advertiser on public.campaigns for insert with check (advertiser_id=auth.uid() and public.has_role(array['advertiser']::public.app_role[]));
create policy campaigns_update_owner_or_staff on public.campaigns for update using (advertiser_id=auth.uid() or public.has_role(array['super_admin','manager']::public.app_role[])) with check (advertiser_id=auth.uid() or public.has_role(array['super_admin','manager']::public.app_role[]));
create policy campaign_tasks_read on public.campaign_tasks for select using (exists(select 1 from public.campaigns c where c.id=campaign_id and (c.advertiser_id=auth.uid() or public.is_staff())) or (status='published' and exists(select 1 from public.campaigns c where c.id=campaign_id and c.status in ('running','scheduled'))));
create policy campaign_tasks_staff_manage on public.campaign_tasks for all using (public.has_role(array['super_admin','manager']::public.app_role[]) or exists(select 1 from public.campaigns c where c.id=campaign_id and c.advertiser_id=auth.uid())) with check (public.has_role(array['super_admin','manager']::public.app_role[]) or exists(select 1 from public.campaigns c where c.id=campaign_id and c.advertiser_id=auth.uid()));
create policy campaign_orders_owner_or_staff on public.campaign_orders for select using (advertiser_id=auth.uid() or public.is_staff());
create policy task_assignments_owner_or_staff on public.task_assignments for select using (tasker_id=auth.uid() or public.is_staff());
create policy task_assignments_insert_tasker on public.task_assignments for insert with check (tasker_id=auth.uid() and public.has_role(array['tasker','customer']::public.app_role[]));
create policy task_assignments_update_owner_or_staff on public.task_assignments for update using (tasker_id=auth.uid() or public.has_role(array['super_admin','manager','support_admin']::public.app_role[])) with check (tasker_id=auth.uid() or public.has_role(array['super_admin','manager','support_admin']::public.app_role[]));
create policy referrals_read_owner_or_staff on public.referrals for select using (referrer_id=auth.uid() or referred_user_id=auth.uid() or public.is_staff());
create policy wallets_read_owner_or_staff on public.wallets for select using (user_id=auth.uid() or public.has_role(array['finance_admin','super_admin']::public.app_role[]));
create policy ledger_read_owner_or_finance on public.wallet_ledger for select using (user_id=auth.uid() or public.has_role(array['finance_admin','super_admin']::public.app_role[]));
create policy earnings_read_owner_or_staff on public.earnings for select using (user_id=auth.uid() or public.is_staff());
create policy bank_accounts_owner_or_finance on public.bank_accounts for select using (user_id=auth.uid() or public.has_role(array['finance_admin','super_admin']::public.app_role[]));
create policy bank_accounts_owner_insert on public.bank_accounts for insert with check (user_id=auth.uid());
create policy bank_accounts_owner_update on public.bank_accounts for update using (user_id=auth.uid()) with check (user_id=auth.uid());
create policy withdrawals_owner_or_finance on public.withdrawal_requests for select using (user_id=auth.uid() or public.has_role(array['finance_admin','super_admin']::public.app_role[]));
create policy payment_transactions_owner_or_finance on public.payment_transactions for select using (user_id=auth.uid() or public.has_role(array['finance_admin','super_admin']::public.app_role[]));
create policy refunds_owner_or_staff on public.refunds for select using (requested_by=auth.uid() or public.has_role(array['finance_admin','super_admin']::public.app_role[]));
create policy business_profiles_public_or_owner on public.business_profiles for select using (status='published' or owner_id=auth.uid() or public.is_staff());
create policy business_profiles_owner_manage on public.business_profiles for all using (owner_id=auth.uid() or public.has_role(array['super_admin','manager']::public.app_role[])) with check (owner_id=auth.uid() or public.has_role(array['super_admin','manager']::public.app_role[]));
create policy products_public_or_owner on public.products for select using (status='published' or exists(select 1 from public.business_profiles b where b.id=business_id and b.owner_id=auth.uid()) or public.is_staff());
create policy products_owner_manage on public.products for all using (exists(select 1 from public.business_profiles b where b.id=business_id and b.owner_id=auth.uid()) or public.has_role(array['super_admin','manager']::public.app_role[])) with check (exists(select 1 from public.business_profiles b where b.id=business_id and b.owner_id=auth.uid()) or public.has_role(array['super_admin','manager']::public.app_role[]));
create policy conversation_members_read_self on public.conversation_members for select using (user_id=auth.uid());
create policy conversations_member_read on public.conversations for select using (exists(select 1 from public.conversation_members cm where cm.conversation_id=id and cm.user_id=auth.uid()));
create policy messages_member_read on public.messages for select using (exists(select 1 from public.conversation_members cm where cm.conversation_id=conversation_id and cm.user_id=auth.uid()));
create policy messages_member_insert on public.messages for insert with check (sender_id=auth.uid() and exists(select 1 from public.conversation_members cm where cm.conversation_id=conversation_id and cm.user_id=auth.uid()));
create policy news_posts_published_read on public.news_posts for select using (status='published' or public.has_role(array['super_admin','manager','support_admin']::public.app_role[]));
create policy news_posts_staff_manage on public.news_posts for all using (public.has_role(array['super_admin','manager','support_admin']::public.app_role[])) with check (public.has_role(array['super_admin','manager','support_admin']::public.app_role[]));
create policy support_tickets_owner_or_staff on public.support_tickets for select using (user_id=auth.uid() or public.has_role(array['support_admin','manager','super_admin']::public.app_role[]));
create policy support_tickets_owner_insert on public.support_tickets for insert with check (user_id=auth.uid());
create policy support_tickets_staff_update on public.support_tickets for update using (public.has_role(array['support_admin','manager','super_admin']::public.app_role[])) with check (public.has_role(array['support_admin','manager','super_admin']::public.app_role[]));
create policy support_messages_ticket_member_read on public.support_messages for select using (exists(select 1 from public.support_tickets t where t.id=ticket_id and (t.user_id=auth.uid() or public.has_role(array['support_admin','manager','super_admin']::public.app_role[]))));
create policy support_messages_ticket_member_insert on public.support_messages for insert with check (sender_id=auth.uid() and exists(select 1 from public.support_tickets t where t.id=ticket_id and (t.user_id=auth.uid() or public.has_role(array['support_admin','manager','super_admin']::public.app_role[]))));
create policy notifications_owner_read on public.notifications for select using (user_id=auth.uid());
create policy notifications_owner_update on public.notifications for update using (user_id=auth.uid()) with check (user_id=auth.uid());

-- No direct client INSERT/UPDATE/DELETE policies are granted for wallet balances, ledger, payouts, payment records or webhook events.
-- Those mutations must be performed by trusted RPCs and server-only service-role handlers.

-- -----------------------------------------------------------------------------
-- FUNCTION EXECUTION PRIVILEGES
-- -----------------------------------------------------------------------------
revoke all on function public.credit_wallet(uuid,public.wallet_type,bigint,text,text,uuid,text,text,uuid) from public, anon, authenticated;
revoke all on function public.debit_wallet(uuid,public.wallet_type,bigint,text,text,uuid,text,text,uuid) from public, anon, authenticated;
grant execute on function public.approve_task_submission(uuid,text) to authenticated;
grant execute on function public.reject_task_submission(uuid,text) to authenticated;
grant execute on function public.request_withdrawal(public.wallet_type,bigint,uuid,text) to authenticated;
grant execute on function public.update_withdrawal_status(uuid,public.payout_status,text,text) to authenticated;
grant execute on function public.qualify_referral(uuid) to authenticated;

-- Default table privileges for Supabase API roles. RLS remains the authorization boundary.
grant select on all tables in schema public to authenticated;
grant select on public.task_catalog,public.subscription_plans,public.news_posts to anon;
grant insert,update on public.profiles to authenticated;
grant insert on public.campaigns,public.task_assignments,public.bank_accounts,public.support_tickets to authenticated;
grant update on public.campaigns,public.task_assignments,public.bank_accounts,public.notifications to authenticated;
grant insert on public.messages,public.support_messages to authenticated;

commit;
