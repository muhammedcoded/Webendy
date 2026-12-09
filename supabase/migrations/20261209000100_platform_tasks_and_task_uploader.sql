-- Webendy platform tasks, one-time task rewards and Task Uploader access.
begin;


create or replace function public.is_staff()
returns boolean language sql stable security definer set search_path=public as $$
  select public.has_role(array['finance_admin','manager','support_admin','task_uploader','super_admin']::public.app_role[]);
$$;

create table if not exists public.platform_tasks (
  id uuid primary key default gen_random_uuid(),
  title text not null,
  description text not null,
  category text not null,
  platform text not null,
  task_type text not null,
  reward_kobo bigint not null check(reward_kobo > 0),
  quantity integer not null check(quantity > 0),
  completed_count integer not null default 0 check(completed_count >= 0),
  video_url text,
  minimum_watch_seconds integer not null default 0 check(minimum_watch_seconds >= 0),
  proof_required boolean not null default true,
  status text not null default 'draft' check(status in ('draft','active','paused','completed','cancelled')),
  created_by uuid not null references public.profiles(id),
  created_at timestamptz not null default now(),
  updated_at timestamptz not null default now(),
  check(completed_count <= quantity)
);

create table if not exists public.platform_task_assignments (
  id uuid primary key default gen_random_uuid(),
  task_id uuid not null references public.platform_tasks(id) on delete cascade,
  tasker_id uuid not null references public.profiles(id) on delete cascade,
  status text not null default 'in_progress' check(status in ('in_progress','submitted','approved','rejected','cancelled')),
  reward_kobo bigint not null check(reward_kobo > 0),
  proof_text text,
  proof_url text,
  watched_seconds integer not null default 0 check(watched_seconds >= 0),
  submitted_at timestamptz,
  reviewed_at timestamptz,
  reviewed_by uuid references public.profiles(id),
  reviewer_note text,
  created_at timestamptz not null default now(),
  updated_at timestamptz not null default now(),
  unique(task_id,tasker_id)
);
create index if not exists platform_task_assignments_tasker_idx on public.platform_task_assignments(tasker_id,status,created_at desc);
create index if not exists platform_tasks_status_idx on public.platform_tasks(status,created_at desc);

alter table public.platform_tasks enable row level security;
alter table public.platform_task_assignments enable row level security;

drop policy if exists platform_tasks_read_active_or_staff on public.platform_tasks;
create policy platform_tasks_read_active_or_staff on public.platform_tasks for select to authenticated
using (status='active' or created_by=auth.uid() or public.has_role(array['super_admin','task_uploader','manager']::public.app_role[]));

drop policy if exists platform_tasks_staff_insert on public.platform_tasks;
create policy platform_tasks_staff_insert on public.platform_tasks for insert to authenticated
with check (public.has_role(array['super_admin','task_uploader']::public.app_role[]) and created_by=auth.uid());

drop policy if exists platform_tasks_staff_update on public.platform_tasks;
create policy platform_tasks_staff_update on public.platform_tasks for update to authenticated
using (public.has_role(array['super_admin','task_uploader']::public.app_role[]))
with check (public.has_role(array['super_admin','task_uploader']::public.app_role[]));

drop policy if exists platform_assignments_owner_read on public.platform_task_assignments;
create policy platform_assignments_owner_read on public.platform_task_assignments for select to authenticated
using (tasker_id=auth.uid() or public.has_role(array['super_admin','task_uploader','manager','support_admin']::public.app_role[]));

create or replace function public.claim_platform_task(p_task_id uuid)
returns uuid language plpgsql security definer set search_path=public as $$
declare v_task public.platform_tasks; v_assignment uuid; v_active boolean; v_reserved integer;
begin
  if auth.uid() is null then raise exception 'Please sign in to accept a task.'; end if;
  if not exists(select 1 from public.profiles where id=auth.uid() and primary_role in ('tasker','customer') and account_status='active') then raise exception 'An active Tasker account is required.'; end if;
  select exists(select 1 from public.user_subscriptions us where us.user_id=auth.uid() and us.status='active' and (us.ends_at is null or us.ends_at>now())) into v_active;
  if not coalesce(v_active,false) then raise exception 'An active Tasker subscription is required before accepting earning tasks.'; end if;
  select * into v_task from public.platform_tasks where id=p_task_id and status='active' for update;
  if not found then raise exception 'This task is no longer available.'; end if;
  select count(*) into v_reserved from public.platform_task_assignments where task_id=v_task.id and status in ('in_progress','submitted','approved');
  if v_reserved >= v_task.quantity then raise exception 'This task has reached its completion limit.'; end if;
  insert into public.platform_task_assignments(task_id,tasker_id,reward_kobo)
  values(v_task.id,auth.uid(),v_task.reward_kobo)
  on conflict(task_id,tasker_id) do nothing
  returning id into v_assignment;
  if v_assignment is null then raise exception 'You have already accepted this task. Rewards are limited to one per user for each task.'; end if;
  return v_assignment;
end; $$;

create or replace function public.submit_platform_task_proof(p_assignment_id uuid,p_proof_text text default null,p_proof_url text default null,p_watched_seconds integer default 0)
returns void language plpgsql security definer set search_path=public as $$
declare v_assignment public.platform_task_assignments; v_task public.platform_tasks;
begin
  select * into v_assignment from public.platform_task_assignments where id=p_assignment_id and tasker_id=auth.uid() for update;
  if not found then raise exception 'Task assignment not found.'; end if;
  if v_assignment.status<>'in_progress' then raise exception 'This task has already been submitted or completed.'; end if;
  select * into v_task from public.platform_tasks where id=v_assignment.task_id;
  if v_task.video_url is not null and coalesce(p_watched_seconds,0)<v_task.minimum_watch_seconds then raise exception 'Watch the required video duration before submitting.'; end if;
  if v_task.proof_required and coalesce(trim(p_proof_text),'')='' and coalesce(trim(p_proof_url),'')='' then raise exception 'Please provide the required completion proof.'; end if;
  update public.platform_task_assignments set status='submitted',proof_text=nullif(trim(p_proof_text),''),proof_url=nullif(trim(p_proof_url),''),watched_seconds=greatest(0,coalesce(p_watched_seconds,0)),submitted_at=now(),updated_at=now() where id=p_assignment_id;
end; $$;

create or replace function public.review_platform_task(p_assignment_id uuid,p_approve boolean,p_note text default null)
returns uuid language plpgsql security definer set search_path=public as $$
declare v_assignment public.platform_task_assignments; v_task public.platform_tasks; v_ledger uuid;
begin
  if not public.has_role(array['super_admin','task_uploader','manager']::public.app_role[]) then raise exception 'You are not authorised to review platform tasks.'; end if;
  select * into v_assignment from public.platform_task_assignments where id=p_assignment_id for update;
  if not found then raise exception 'Task submission not found.'; end if;
  if v_assignment.status='approved' then
    select ledger_id into v_ledger from public.earnings where source_type='task' and source_id=p_assignment_id and user_id=v_assignment.tasker_id;
    return v_ledger;
  end if;
  if v_assignment.status not in ('submitted') then raise exception 'This submission is not awaiting review.'; end if;
  select * into v_task from public.platform_tasks where id=v_assignment.task_id for update;
  if p_approve then
    if v_task.completed_count>=v_task.quantity then raise exception 'The task completion limit has been reached.'; end if;
    update public.platform_task_assignments set status='approved',reviewed_at=now(),reviewed_by=auth.uid(),reviewer_note=p_note,updated_at=now() where id=p_assignment_id;
    v_ledger:=public.credit_wallet(v_assignment.tasker_id,'task',v_assignment.reward_kobo,'task_reward','platform_task',p_assignment_id,'platform-task-reward:'||p_assignment_id::text,'Approved Webendy platform task reward',auth.uid());
    insert into public.earnings(user_id,wallet_type,source_type,source_id,amount_kobo,status,approved_by,approved_at,ledger_id)
    values(v_assignment.tasker_id,'task','task',p_assignment_id,v_assignment.reward_kobo,'available',auth.uid(),now(),v_ledger)
    on conflict(source_type,source_id,user_id) do nothing;
    update public.platform_tasks set completed_count=completed_count+1,status=case when completed_count+1>=quantity then 'completed' else status end,updated_at=now() where id=v_task.id;
    return v_ledger;
  else
    update public.platform_task_assignments set status='rejected',reviewed_at=now(),reviewed_by=auth.uid(),reviewer_note=coalesce(nullif(trim(p_note),''),'Proof did not meet the task requirements.'),updated_at=now() where id=p_assignment_id;
    return null;
  end if;
end; $$;

grant execute on function public.claim_platform_task(uuid) to authenticated;
grant execute on function public.submit_platform_task_proof(uuid,text,text,integer) to authenticated;
grant execute on function public.review_platform_task(uuid,boolean,text) to authenticated;

-- Make the existing advertiser catalogue selectable with an initial tasker reward.
-- Super Admin can change every reward from Tasks & Earnings > Task Catalogue & Rewards.
update public.task_catalog
set active=true,
    tasker_reward_kobo=case when tasker_reward_kobo<=0 then greatest(5000,round(advertiser_price_kobo*0.50)::bigint) else tasker_reward_kobo end,
    updated_at=now()
where active is false or tasker_reward_kobo<=0;

commit;
