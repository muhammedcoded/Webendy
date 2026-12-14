-- Webendy tasker earning policy: automatic rewards by default, opt-in manual review,
-- one assignment per task per tasker, and a maximum of three task starts per Lagos day.
begin;

-- The limit is one assignment for each task and each tasker, not one per URL.
drop index if exists public.platform_task_assignments_one_url_per_tasker;

-- Preserve manual review only where the creator explicitly enabled it in task_config.
update public.platform_tasks
set proof_required = coalesce((task_config->>'manual_review')::boolean, false),
    task_config = coalesce(task_config, '{}'::jsonb)
where true;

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

  -- Serialize claims per tasker so simultaneous clicks cannot exceed three per day.
  perform 1 from public.profiles where id = auth.uid() for update;

  select
    (select count(*) from public.platform_task_assignments a
      where a.tasker_id = auth.uid()
        and (a.created_at at time zone 'Africa/Lagos')::date = v_today
        )
    +
    (select count(*) from public.task_assignments a
      where a.tasker_id = auth.uid()
        and (a.created_at at time zone 'Africa/Lagos')::date = v_today)
  into v_count;

  if v_count >= 3 then
    raise exception 'You can accept a maximum of three tasks per day.';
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


  insert into public.platform_task_assignments(task_id, tasker_id, reward_kobo, source_url)
  values (v_task.id, auth.uid(), v_task.reward_kobo, v_task.source_url)
  returning id into v_assignment;

  return v_assignment;
exception
  when unique_violation then
    raise exception 'You have already accepted this task or content URL.';
end;
$$;

create or replace function public.complete_platform_task(
  p_assignment_id uuid,
  p_watched_seconds integer default 0
)
returns uuid
language plpgsql
security definer
set search_path=public
as $$
declare
  v_assignment public.platform_task_assignments;
  v_task public.platform_tasks;
  v_ledger uuid;
  v_required integer;
  v_watched integer := greatest(0, coalesce(p_watched_seconds, 0));
begin
  if auth.uid() is null then
    raise exception 'Please sign in to complete this task.';
  end if;

  select * into v_assignment
  from public.platform_task_assignments
  where id=p_assignment_id and tasker_id=auth.uid()
  for update;
  if not found then raise exception 'Task assignment not found.'; end if;

  if v_assignment.status='approved' then
    select ledger_id into v_ledger
    from public.earnings
    where source_type='task' and source_id=p_assignment_id and user_id=auth.uid();
    return v_ledger;
  end if;
  if v_assignment.status<>'in_progress' then
    raise exception 'This task has already been submitted or completed.';
  end if;

  select * into v_task
  from public.platform_tasks
  where id=v_assignment.task_id
  for update;
  if not found then raise exception 'This task is no longer available.'; end if;

  if v_task.proof_required or coalesce((v_task.task_config->>'manual_review')::boolean, false) then
    raise exception 'This task requires a video or file upload and staff review.';
  end if;

  v_required := greatest(0, coalesce(v_task.minimum_watch_seconds, 0));
  if v_watched < v_required then
    raise exception 'The required playback or listening time has not been completed.';
  end if;
  if extract(epoch from (now()-v_assignment.created_at)) < v_required then
    raise exception 'Please complete the required task duration before claiming your reward.';
  end if;

  if v_task.status not in ('active','completed') then
    raise exception 'This task is no longer active.';
  end if;
  if coalesce(v_task.completed_count,0)>=coalesce(v_task.quantity,0) then
    raise exception 'This task has reached its completion limit.';
  end if;

  update public.platform_task_assignments
  set status='approved',
      watched_seconds=greatest(v_watched,coalesce(watched_seconds,0)),
      reviewed_at=now(),
      reviewer_note='Automatically completed after the required task duration.',
      updated_at=now()
  where id=p_assignment_id;

  v_ledger:=public.credit_wallet(
    v_assignment.tasker_id,
    'task',
    v_assignment.reward_kobo,
    'task_reward',
    'platform_task',
    p_assignment_id,
    'platform-task-reward:'||p_assignment_id::text,
    'Completed Webendy platform task reward',
    auth.uid()
  );

  insert into public.earnings(user_id,wallet_type,source_type,source_id,amount_kobo,status,approved_by,approved_at,ledger_id)
  values(v_assignment.tasker_id,'task','task',p_assignment_id,v_assignment.reward_kobo,'available',null,now(),v_ledger)
  on conflict(source_type,source_id,user_id) do nothing;

  update public.platform_tasks
  set completed_count=completed_count+1,
      status=case when completed_count+1>=quantity then 'completed' else status end,
      updated_at=now()
  where id=v_task.id;

  return v_ledger;
end;
$$;


create or replace function public.enforce_campaign_tasker_subscription_and_daily_limit()
returns trigger language plpgsql security definer set search_path=public as $$
declare v_active boolean; v_count integer; v_today date:=(now() at time zone 'Africa/Lagos')::date;
begin
  if new.tasker_id is distinct from auth.uid() then
    if not public.has_role(array['super_admin','manager','task_uploader']::public.app_role[]) then raise exception 'Cannot create an assignment for another user.'; end if;
  end if;
  select exists(select 1 from public.user_subscriptions where user_id=new.tasker_id and status='active' and (ends_at is null or ends_at>now())) into v_active;
  if not coalesce(v_active,false) then raise exception 'An active Tasker subscription is required before accepting earning tasks.'; end if;
  perform 1 from public.profiles where id=new.tasker_id for update;
  select (select count(*) from public.platform_task_assignments a where a.tasker_id=new.tasker_id and (a.created_at at time zone 'Africa/Lagos')::date=v_today ) +
         (select count(*) from public.task_assignments a where a.tasker_id=new.tasker_id and (a.created_at at time zone 'Africa/Lagos')::date=v_today )
    into v_count;
  if v_count>=3 then raise exception 'You can accept a maximum of three tasks per day.'; end if;
  return new;
end; $$;


revoke all on function public.claim_platform_task(uuid) from public, anon;
grant execute on function public.claim_platform_task(uuid) to authenticated;
revoke all on function public.complete_platform_task(uuid,integer) from public, anon;
grant execute on function public.complete_platform_task(uuid,integer) to authenticated;

commit;
