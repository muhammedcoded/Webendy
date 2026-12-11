-- Task execution modes: action-based tasks auto-credit after a server-checked elapsed time;
-- video/file upload tasks remain in review until staff approval.
begin;

alter table public.platform_tasks
  alter column proof_required set default false;

-- Existing tasks that are clearly upload/recording tasks remain manual-review tasks.
update public.platform_tasks
set proof_required = true
where lower(coalesce(task_type,'')) like '%upload%'
   or lower(coalesce(task_type,'')) like '%recording%'
   or lower(coalesce(task_type,'')) like '%record a%';

create or replace function public.complete_platform_task(p_assignment_id uuid)
returns uuid
language plpgsql
security definer
set search_path=public
as $$
declare
  v_assignment public.platform_task_assignments;
  v_task public.platform_tasks;
  v_ledger uuid;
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

  if v_task.proof_required
     or lower(coalesce(v_task.task_type,'')) like '%upload%'
     or lower(coalesce(v_task.task_type,'')) like '%recording%'
     or lower(coalesce(v_task.task_type,'')) like '%record a%' then
    raise exception 'This task requires a video or file upload and staff review.';
  end if;

  if extract(epoch from (now()-v_assignment.created_at)) < greatest(0,coalesce(v_task.minimum_watch_seconds,0)) then
    raise exception 'Please complete the required task duration before claiming your reward.';
  end if;

  if v_task.status not in ('active','completed') then
    raise exception 'This task is no longer active.';
  end if;
  if v_task.completed_count>=v_task.quantity then
    raise exception 'This task has reached its completion limit.';
  end if;

  update public.platform_task_assignments
  set status='approved',
      watched_seconds=greatest(0,coalesce(v_task.minimum_watch_seconds,0)),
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

revoke all on function public.complete_platform_task(uuid) from public;
grant execute on function public.complete_platform_task(uuid) to authenticated;

commit;
