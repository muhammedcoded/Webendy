-- Show every currently active platform task that matches the tasker's subscription.
-- The five-task daily limit is enforced when a task is claimed, not when the feed is displayed.
begin;

create or replace function public.get_my_daily_platform_tasks()
returns setof public.platform_tasks
language plpgsql
security definer
set search_path=public
as $$
declare
  v_user uuid := auth.uid();
  v_active boolean := false;
  v_premium boolean := false;
begin
  if v_user is null then
    raise exception 'Please sign in.';
  end if;

  select exists (
    select 1
    from public.user_subscriptions us
    where us.user_id = v_user
      and us.status = 'active'
      and (us.ends_at is null or us.ends_at > now())
  ) into v_active;

  if not coalesce(v_active, false) then
    return;
  end if;

  select exists (
    select 1
    from public.user_subscriptions us
    join public.subscription_plans sp on sp.id = us.plan_id
    where us.user_id = v_user
      and us.status = 'active'
      and (us.ends_at is null or us.ends_at > now())
      and lower(sp.name) like '%premium%'
  ) into v_premium;

  return query
  select t.*
  from public.platform_tasks t
  where t.status = 'active'
    and (t.expires_at is null or t.expires_at > now())
    and (coalesce(t.audience_tier, 'all') = 'all' or v_premium)
    and coalesce(t.completed_count, 0) < coalesce(t.quantity, 0)
  order by t.created_at desc;
end;
$$;

create or replace function public.claim_platform_task(p_task_id uuid)
returns uuid
language plpgsql
security definer
set search_path=public
as $$
declare
  v_task public.platform_tasks;
  v_assignment uuid;
  v_active boolean := false;
  v_premium boolean := false;
  v_today date := (now() at time zone 'Africa/Lagos')::date;
  v_count integer := 0;
begin
  if auth.uid() is null then
    raise exception 'Please sign in to accept a task.';
  end if;

  if not exists (
    select 1 from public.profiles
    where id = auth.uid()
      and primary_role in ('tasker', 'customer')
      and account_status = 'active'
  ) then
    raise exception 'An active Tasker account is required.';
  end if;

  select exists (
    select 1 from public.user_subscriptions us
    where us.user_id = auth.uid()
      and us.status = 'active'
      and (us.ends_at is null or us.ends_at > now())
  ) into v_active;
  if not coalesce(v_active, false) then
    raise exception 'An active Tasker subscription is required.';
  end if;

  select exists (
    select 1
    from public.user_subscriptions us
    join public.subscription_plans sp on sp.id = us.plan_id
    where us.user_id = auth.uid()
      and us.status = 'active'
      and (us.ends_at is null or us.ends_at > now())
      and lower(sp.name) like '%premium%'
  ) into v_premium;

  -- Serialize claims per tasker so simultaneous clicks cannot exceed five per day.
  perform 1 from public.profiles where id = auth.uid() for update;

  select
    (select count(*) from public.platform_task_assignments a
      where a.tasker_id = auth.uid()
        and (a.created_at at time zone 'Africa/Lagos')::date = v_today
        and a.status in ('in_progress', 'submitted', 'approved'))
    +
    (select count(*) from public.task_assignments a
      where a.tasker_id = auth.uid()
        and (a.created_at at time zone 'Africa/Lagos')::date = v_today
        and a.status in ('in_progress', 'submitted', 'under_review', 'approved'))
  into v_count;

  if v_count >= 5 then
    raise exception 'You can accept a maximum of five tasks per day.';
  end if;

  select * into v_task
  from public.platform_tasks
  where id = p_task_id
    and status = 'active'
    and (expires_at is null or expires_at > now())
  for update;

  if not found then
    raise exception 'This task is no longer available or has expired.';
  end if;

  if coalesce(v_task.audience_tier, 'all') = 'premium' and not v_premium then
    raise exception 'This task is available to Premium subscribers only.';
  end if;

  if coalesce(v_task.completed_count, 0) >= coalesce(v_task.quantity, 0) then
    raise exception 'This task has reached its completion limit.';
  end if;

  if exists (
    select 1 from public.platform_task_assignments a
    where a.tasker_id = auth.uid()
      and a.task_id = v_task.id
      and a.status <> 'rejected'
  ) then
    raise exception 'You have already accepted or completed this task.';
  end if;

  if coalesce(v_task.source_url, '') <> '' and exists (
    select 1 from public.platform_task_assignments a
    where a.tasker_id = auth.uid()
      and lower(trim(coalesce(a.source_url, ''))) = lower(trim(v_task.source_url))
      and a.status <> 'rejected'
  ) then
    raise exception 'You have already accepted or completed a task for this content URL.';
  end if;

  insert into public.platform_task_assignments(task_id, tasker_id, reward_kobo, source_url)
  values (v_task.id, auth.uid(), v_task.reward_kobo, v_task.source_url)
  returning id into v_assignment;

  return v_assignment;
exception
  when unique_violation then
    raise exception 'You have already accepted this task or content URL.';
end;
$$;

revoke all on function public.get_my_daily_platform_tasks() from public, anon;
grant execute on function public.get_my_daily_platform_tasks() to authenticated;
revoke all on function public.claim_platform_task(uuid) from public, anon;
grant execute on function public.claim_platform_task(uuid) to authenticated;

commit;
