-- Make automatic completion the database default. Manual review is opt-in only.
begin;

alter table public.platform_tasks
  alter column proof_required set default false;

update public.platform_tasks
set proof_required = coalesce((task_config->>'manual_review')::boolean, false)
where true;

-- For externally opened TikTok videos, require the Webendy task window and a
-- 30-second minimum supplied by the task UI. This is an elapsed-time gate,
-- not proof of human attention or actual playback.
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
