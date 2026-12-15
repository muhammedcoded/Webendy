-- Persist TikTok playback evidence and require server-recorded progress before wallet credit.
begin;

alter table public.platform_task_assignments
  add column if not exists tiktok_last_position numeric(12,3),
  add column if not exists tiktok_last_heartbeat_at timestamptz,
  add column if not exists tiktok_playback_state text not null default 'paused';

create or replace function public.record_platform_task_playback_progress(
  p_assignment_id uuid,
  p_current_position numeric,
  p_playback_state text
)
returns integer
language plpgsql
security definer
set search_path=public
as $$
declare
  v_assignment public.platform_task_assignments;
  v_task public.platform_tasks;
  v_elapsed numeric;
  v_delta numeric;
  v_increment integer := 0;
begin
  if auth.uid() is null then raise exception 'Please sign in.'; end if;
  if p_playback_state not in ('playing','paused','buffering','ended') then
    raise exception 'Invalid playback state.';
  end if;
  if p_current_position is null or p_current_position < 0 then
    raise exception 'Invalid TikTok playback position.';
  end if;

  select * into v_assignment
  from public.platform_task_assignments
  where id=p_assignment_id and tasker_id=auth.uid()
  for update;
  if not found then raise exception 'Task assignment not found.'; end if;
  if v_assignment.status <> 'in_progress' then
    raise exception 'This task is no longer in progress.';
  end if;

  select * into v_task from public.platform_tasks where id=v_assignment.task_id;
  if not found or lower(coalesce(v_task.task_type,'')) not like '%tiktok%' then
    raise exception 'Playback progress can only be recorded for TikTok tasks.';
  end if;

  if p_playback_state='playing' then
    if v_assignment.tiktok_playback_state='playing'
       and v_assignment.tiktok_last_heartbeat_at is not null
       and v_assignment.tiktok_last_position is not null then
      v_elapsed := extract(epoch from (now()-v_assignment.tiktok_last_heartbeat_at));
      v_delta := p_current_position-v_assignment.tiktok_last_position;
      if v_elapsed between 0.8 and 6
         and v_delta between 0.5 and 6 then
        v_increment := least(8, floor(least(v_elapsed,v_delta))::integer);
      end if;
    end if;

    update public.platform_task_assignments
    set watched_seconds=least(86400,coalesce(watched_seconds,0)+v_increment),
        tiktok_last_position=p_current_position,
        tiktok_last_heartbeat_at=now(),
        tiktok_playback_state='playing',
        updated_at=now()
    where id=p_assignment_id;
  else
    update public.platform_task_assignments
    set tiktok_last_position=p_current_position,
        tiktok_last_heartbeat_at=null,
        tiktok_playback_state=p_playback_state,
        updated_at=now()
    where id=p_assignment_id;
  end if;

  return (select watched_seconds from public.platform_task_assignments where id=p_assignment_id);
end;
$$;

revoke all on function public.record_platform_task_playback_progress(uuid,numeric,text) from public, anon;
grant execute on function public.record_platform_task_playback_progress(uuid,numeric,text) to authenticated;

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

  if v_assignment.status in ('approved','completed') then
    select ledger_id into v_ledger
    from public.earnings
    where source_type='task' and source_id=p_assignment_id and user_id=auth.uid();
    if v_ledger is null then
      raise exception 'Task is marked completed but its wallet credit could not be found. Contact Webendy support.';
    end if;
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

  if v_task.proof_required
     or coalesce((v_task.task_config->>'manual_review')::boolean, false) then
    raise exception 'This task requires proof and staff review.';
  end if;

  v_required := case
    when lower(coalesce(v_task.task_type,'')) like '%website%' then 10
    when lower(coalesce(v_task.task_type,'')) like '%tiktok%' then greatest(30, coalesce(v_task.minimum_watch_seconds, 30))
    else greatest(0, coalesce(v_task.minimum_watch_seconds, 0))
  end;

  -- TikTok completion uses server-recorded playback progress, not a client-supplied counter.
  if lower(coalesce(v_task.task_type,'')) like '%tiktok%' then
    v_watched := greatest(0, coalesce(v_assignment.watched_seconds,0));
  end if;

  if v_watched < v_required then
    raise exception 'The required task duration has not been completed.';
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

revoke all on function public.complete_platform_task(uuid,integer) from public, anon;
grant execute on function public.complete_platform_task(uuid,integer) to authenticated;

commit;
