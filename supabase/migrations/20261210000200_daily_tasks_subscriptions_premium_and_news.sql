-- Webendy daily task allocation, subscription gates, premium access and editorial permissions.
begin;

alter table public.platform_tasks
  add column if not exists source_url text,
  add column if not exists audience_tier text not null default 'all' check (audience_tier in ('all','premium')),
  add column if not exists news_post_id uuid references public.news_posts(id) on delete set null;

create index if not exists platform_tasks_source_url_idx on public.platform_tasks (lower(trim(source_url))) where source_url is not null;
create index if not exists platform_tasks_created_status_idx on public.platform_tasks (created_at desc, status);

-- Keep one claimable task URL per user, even if staff create duplicate task records.
alter table public.platform_task_assignments
  add column if not exists source_url text;

create unique index if not exists platform_task_assignments_one_url_per_tasker
  on public.platform_task_assignments (tasker_id, lower(trim(source_url)))
  where source_url is not null and status <> 'rejected';

-- Stable personalised daily feed: each tasker receives up to five distinct tasks from today's pool.
create table if not exists public.tasker_daily_task_feed (
  id uuid primary key default gen_random_uuid(),
  tasker_id uuid not null references public.profiles(id) on delete cascade,
  feed_date date not null,
  task_id uuid not null references public.platform_tasks(id) on delete cascade,
  created_at timestamptz not null default now(),
  unique(tasker_id, feed_date, task_id)
);
create index if not exists tasker_daily_feed_lookup on public.tasker_daily_task_feed(tasker_id,feed_date);
alter table public.tasker_daily_task_feed enable row level security;
drop policy if exists tasker_daily_feed_owner_read on public.tasker_daily_task_feed;
create policy tasker_daily_feed_owner_read on public.tasker_daily_task_feed
for select to authenticated using(tasker_id=auth.uid());

-- Task uploader and super admin can create at most ten platform tasks per Nigerian calendar day.
create or replace function public.enforce_platform_task_daily_creation_limit()
returns trigger language plpgsql security definer set search_path=public as $$
declare v_count integer;
begin
  if tg_op='INSERT' and new.status in ('active','draft') then
    select count(*) into v_count
    from public.platform_tasks
    where (created_at at time zone 'Africa/Lagos')::date=(now() at time zone 'Africa/Lagos')::date;
    if v_count>=10 then
      raise exception 'The daily limit is ten platform tasks per staff member.';
    end if;
  end if;
  return new;
end; $$;
drop trigger if exists platform_task_daily_creation_limit on public.platform_tasks;
create trigger platform_task_daily_creation_limit before insert on public.platform_tasks
for each row execute function public.enforce_platform_task_daily_creation_limit();

-- Staff can manage editorial content. Published articles remain publicly readable.
drop policy if exists news_posts_staff_manage on public.news_posts;
create policy news_posts_staff_manage on public.news_posts for all to authenticated
using (public.has_role(array['super_admin','manager','task_uploader']::public.app_role[]))
with check (public.has_role(array['super_admin','manager','task_uploader']::public.app_role[]));
grant select,insert,update,delete on public.news_posts to authenticated;

create or replace function public.get_my_daily_platform_tasks()
returns setof public.platform_tasks
language plpgsql security definer set search_path=public as $$
declare v_user uuid:=auth.uid(); v_today date:=(now() at time zone 'Africa/Lagos')::date; v_active boolean; v_premium boolean;
begin
  if v_user is null then raise exception 'Please sign in.'; end if;
  select exists(
    select 1 from public.user_subscriptions us
    join public.subscription_plans sp on sp.id=us.plan_id
    where us.user_id=v_user and us.status='active'
      and (us.ends_at is null or us.ends_at>now())
  ) into v_active;
  if not coalesce(v_active,false) then
    return;
  end if;
  select exists(
    select 1 from public.user_subscriptions us
    join public.subscription_plans sp on sp.id=us.plan_id
    where us.user_id=v_user and us.status='active'
      and (us.ends_at is null or us.ends_at>now())
      and lower(sp.name) like '%premium%'
  ) into v_premium;

  -- Once assigned, today's selection stays stable for that tasker.
  if not exists(select 1 from public.tasker_daily_task_feed f where f.tasker_id=v_user and f.feed_date=v_today) then
    insert into public.tasker_daily_task_feed(tasker_id,feed_date,task_id)
    select v_user,v_today,t.id
    from public.platform_tasks t
    where t.status='active'
      and (t.created_at at time zone 'Africa/Lagos')::date=v_today
      and (t.audience_tier='all' or v_premium)
    order by md5(t.id::text||v_user::text||v_today::text)
    limit 5
    on conflict do nothing;
  end if;

  return query
  select t.* from public.platform_tasks t
  join public.tasker_daily_task_feed f on f.task_id=t.id
  where f.tasker_id=v_user and f.feed_date=v_today
    and t.status='active'
  order by f.created_at,t.created_at;
end; $$;

create or replace function public.claim_platform_task(p_task_id uuid)
returns uuid language plpgsql security definer set search_path=public as $$
declare
  v_task public.platform_tasks;
  v_assignment uuid;
  v_active boolean;
  v_premium boolean;
  v_today date:=(now() at time zone 'Africa/Lagos')::date;
  v_count integer;
begin
  if auth.uid() is null then raise exception 'Please sign in to accept a task.'; end if;
  if not exists(select 1 from public.profiles where id=auth.uid() and primary_role in ('tasker','customer') and account_status='active') then
    raise exception 'An active Tasker account is required.';
  end if;
  select exists(select 1 from public.user_subscriptions us where us.user_id=auth.uid() and us.status='active' and (us.ends_at is null or us.ends_at>now())) into v_active;
  if not coalesce(v_active,false) then raise exception 'An active Tasker subscription is required.'; end if;
  select exists(select 1 from public.user_subscriptions us join public.subscription_plans sp on sp.id=us.plan_id
    where us.user_id=auth.uid() and us.status='active' and (us.ends_at is null or us.ends_at>now()) and lower(sp.name) like '%premium%') into v_premium;

  perform 1 from public.profiles where id=auth.uid() for update;
  select
    (select count(*) from public.platform_task_assignments a where a.tasker_id=auth.uid()
      and (a.created_at at time zone 'Africa/Lagos')::date=v_today and a.status in ('in_progress','submitted','approved'))
    +
    (select count(*) from public.task_assignments a where a.tasker_id=auth.uid()
      and (a.created_at at time zone 'Africa/Lagos')::date=v_today and a.status in ('in_progress','submitted','under_review','approved'))
  into v_count;
  if v_count>=5 then raise exception 'You can accept a maximum of five tasks per day.'; end if;

  if not exists(select 1 from public.tasker_daily_task_feed f where f.tasker_id=auth.uid() and f.feed_date=v_today and f.task_id=p_task_id) then
    raise exception 'This task is not in your personal task allocation for today.';
  end if;

  select * into v_task from public.platform_tasks where id=p_task_id and status='active' for update;
  if not found then raise exception 'This task is no longer available.'; end if;
  if v_task.audience_tier='premium' and not v_premium then raise exception 'This task is available to Premium subscribers only.'; end if;
  if v_task.completed_count>=v_task.quantity then raise exception 'This task has reached its completion limit.'; end if;
  if exists(select 1 from public.platform_task_assignments a where a.tasker_id=auth.uid()
    and lower(trim(coalesce(a.source_url,'')))=lower(trim(coalesce(v_task.source_url,'')))
    and a.status<>'rejected' and coalesce(v_task.source_url,'')<>'') then
    raise exception 'You have already accepted or completed a task for this content URL.';
  end if;

  insert into public.platform_task_assignments(task_id,tasker_id,reward_kobo,source_url)
  values(v_task.id,auth.uid(),v_task.reward_kobo,v_task.source_url)
  returning id into v_assignment;
  return v_assignment;
exception when unique_violation then
  raise exception 'You have already accepted this task or content URL.';
end; $$;

grant execute on function public.get_my_daily_platform_tasks() to authenticated;
grant execute on function public.claim_platform_task(uuid) to authenticated;

-- Enforce subscription and the five-task daily ceiling for advertiser campaign tasks too.
create or replace function public.enforce_campaign_tasker_subscription_and_daily_limit()
returns trigger language plpgsql security definer set search_path=public as $$
declare v_active boolean; v_count integer; v_today date:=(now() at time zone 'Africa/Lagos')::date;
begin
  if new.tasker_id is distinct from auth.uid() then
    if not public.has_role(array['super_admin','manager','task_uploader']::public.app_role[]) then raise exception 'Cannot create an assignment for another user.'; end if;
  end if;
  select exists(select 1 from public.user_subscriptions where user_id=new.tasker_id and status='active' and (ends_at is null or ends_at>now())) into v_active;
  if not coalesce(v_active,false) then raise exception 'An active Tasker subscription is required before accepting earning tasks.'; end if;
  select
    (select count(*) from public.platform_task_assignments a where a.tasker_id=new.tasker_id
      and (a.created_at at time zone 'Africa/Lagos')::date=v_today and a.status in ('in_progress','submitted','approved'))
    +
    (select count(*) from public.task_assignments a where a.tasker_id=new.tasker_id
      and (a.created_at at time zone 'Africa/Lagos')::date=v_today and a.status in ('in_progress','submitted','under_review','approved'))
  into v_count;
  if v_count>=5 then raise exception 'You can accept a maximum of five tasks per day.'; end if;
  return new;
end; $$;
drop trigger if exists task_assignments_daily_subscription_gate on public.task_assignments;
create trigger task_assignments_daily_subscription_gate before insert on public.task_assignments
for each row execute function public.enforce_campaign_tasker_subscription_and_daily_limit();

-- Subscription gate for creating or editing a Tasker shop and its products.
create or replace function public.require_active_tasker_subscription_for_shop()
returns trigger language plpgsql security definer set search_path=public as $$
declare v_owner uuid; v_active boolean;
begin
  if tg_table_name='business_profiles' then
    v_owner:=new.owner_id;
  else
    v_owner:=(select owner_id from public.business_profiles where id=new.business_id);
  end if;
  select exists(select 1 from public.user_subscriptions where user_id=v_owner and status='active' and (ends_at is null or ends_at>now())) into v_active;
  if not coalesce(v_active,false) then raise exception 'An active Tasker subscription is required to create or manage a shop and its products.'; end if;
  return new;
end; $$;
drop trigger if exists business_profiles_subscription_gate on public.business_profiles;
create trigger business_profiles_subscription_gate before insert or update on public.business_profiles
for each row execute function public.require_active_tasker_subscription_for_shop();
drop trigger if exists products_subscription_gate on public.products;
create trigger products_subscription_gate before insert or update on public.products
for each row execute function public.require_active_tasker_subscription_for_shop();

commit;
