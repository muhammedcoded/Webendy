-- Webendy: platform-created tasks and one-time activity rewards.
-- Run after 20261209000050_task_uploader_role.sql.

create or replace function public.is_staff()
returns boolean language sql stable security definer set search_path = public as $$
  select public.has_role(array['finance_admin','manager','support_admin','super_admin','task_uploader']::public.app_role[]);
$$;

create table if not exists public.platform_tasks (
  id uuid primary key default gen_random_uuid(),
  title text not null,
  description text not null,
  category text not null,
  platform text not null default 'Webendy',
  task_type text not null default 'custom',
  reward_kobo bigint not null check (reward_kobo > 0),
  quantity integer not null check (quantity > 0),
  completed_count integer not null default 0 check (completed_count >= 0),
  video_url text,
  minimum_watch_seconds integer not null default 0 check (minimum_watch_seconds >= 0),
  proof_required boolean not null default true,
  status text not null default 'draft' check (status in ('draft','active','paused','completed','archived')),
  created_by uuid not null references public.profiles(id),
  created_at timestamptz not null default now(),
  updated_at timestamptz not null default now(),
  check (completed_count <= quantity),
  check (video_url is null or video_url ~* '^https://(www\.)?(youtube\.com|youtu\.be)/')
);
create index if not exists platform_tasks_status_created_idx on public.platform_tasks(status, created_at desc);

create table if not exists public.platform_task_assignments (
  id uuid primary key default gen_random_uuid(),
  task_id uuid not null references public.platform_tasks(id) on delete cascade,
  tasker_id uuid not null references public.profiles(id) on delete cascade,
  status text not null default 'in_progress' check (status in ('in_progress','submitted','approved','rejected','cancelled')),
  proof_text text,
  proof_url text,
  watched_seconds integer not null default 0 check (watched_seconds >= 0),
  reward_kobo bigint not null check (reward_kobo > 0),
  submitted_at timestamptz,
  reviewed_at timestamptz,
  reviewed_by uuid references public.profiles(id),
  reviewer_note text,
  created_at timestamptz not null default now(),
  unique(task_id, tasker_id)
);
create index if not exists platform_task_assignments_tasker_idx on public.platform_task_assignments(tasker_id, created_at desc);

alter table public.platform_tasks enable row level security;
alter table public.platform_task_assignments enable row level security;
drop policy if exists platform_tasks_read on public.platform_tasks;
create policy platform_tasks_read on public.platform_tasks for select to authenticated
using (status in ('active','completed') or created_by = auth.uid() or exists(select 1 from public.platform_task_assignments a where a.task_id=platform_tasks.id and a.tasker_id=auth.uid()) or public.has_role(array['super_admin','manager','task_uploader']::public.app_role[]));
drop policy if exists platform_tasks_staff_manage on public.platform_tasks;
create policy platform_tasks_staff_manage on public.platform_tasks for all to authenticated
using (public.has_role(array['super_admin','manager','task_uploader']::public.app_role[]))
with check (public.has_role(array['super_admin','manager','task_uploader']::public.app_role[]));
drop policy if exists platform_task_assignments_read on public.platform_task_assignments;
create policy platform_task_assignments_read on public.platform_task_assignments for select to authenticated
using (tasker_id = auth.uid() or public.has_role(array['super_admin','manager','task_uploader']::public.app_role[]));
grant select, insert, update on public.platform_tasks to authenticated;
grant insert, update on public.task_catalog to authenticated;
grant select on public.platform_task_assignments to authenticated;

create or replace function public.claim_platform_task(p_task_id uuid)
returns uuid language plpgsql security definer set search_path = public as $$
declare v_user uuid := auth.uid(); v_task public.platform_tasks; v_id uuid;
begin
  if v_user is null or not public.has_role(array['tasker','customer']::public.app_role[]) then raise exception 'Tasker account required'; end if;
  if not exists(select 1 from public.user_subscriptions s where s.user_id=v_user and s.status='active' and (s.starts_at is null or s.starts_at<=now()) and (s.ends_at is null or s.ends_at>now())) then raise exception 'An active Tasker subscription is required before starting tasks'; end if;
  select * into v_task from public.platform_tasks where id=p_task_id and status='active' for update;
  if not found then raise exception 'This task is not available'; end if;
  if v_task.completed_count >= v_task.quantity then raise exception 'This task has reached its completion limit'; end if;
  insert into public.platform_task_assignments(task_id,tasker_id,reward_kobo) values(v_task.id,v_user,v_task.reward_kobo) returning id into v_id;
  return v_id;
exception when unique_violation then raise exception 'You have already claimed this task. Each task can be rewarded once per account';
end; $$;

create or replace function public.submit_platform_task_proof(p_assignment_id uuid,p_proof_text text default null,p_proof_url text default null,p_watched_seconds integer default 0)
returns void language plpgsql security definer set search_path = public as $$
declare v_assignment public.platform_task_assignments; v_task public.platform_tasks;
begin
  select * into v_assignment from public.platform_task_assignments where id=p_assignment_id and tasker_id=auth.uid() for update;
  if not found or v_assignment.status <> 'in_progress' then raise exception 'Task assignment not found or already submitted'; end if;
  select * into v_task from public.platform_tasks where id=v_assignment.task_id;
  if v_task.video_url is not null and greatest(coalesce(p_watched_seconds,0),0)<v_task.minimum_watch_seconds then raise exception 'Watch the required portion of the video before submitting'; end if;
  if v_task.proof_required and length(trim(coalesce(p_proof_text,'')))=0 and length(trim(coalesce(p_proof_url,'')))=0 and v_task.video_url is null then raise exception 'Please provide completion proof'; end if;
  update public.platform_task_assignments set proof_text=nullif(trim(p_proof_text),''),proof_url=nullif(trim(p_proof_url),''),watched_seconds=greatest(coalesce(p_watched_seconds,0),0),status='submitted',submitted_at=now() where id=p_assignment_id;
end; $$;

create or replace function public.review_platform_task(p_assignment_id uuid,p_approve boolean,p_note text default null)
returns void language plpgsql security definer set search_path = public as $$
declare v_assignment public.platform_task_assignments; v_task public.platform_tasks;
begin
  if not public.has_role(array['super_admin','manager','task_uploader']::public.app_role[]) then raise exception 'Not authorised to review platform tasks'; end if;
  select * into v_assignment from public.platform_task_assignments where id=p_assignment_id for update;
  if not found or v_assignment.status <> 'submitted' then raise exception 'Submission is not awaiting review'; end if;
  select * into v_task from public.platform_tasks where id=v_assignment.task_id for update;
  if p_approve then
    perform public.credit_wallet(v_assignment.tasker_id,'task',v_assignment.reward_kobo,'platform_task_reward','platform_task_assignment',v_assignment.id,'platform-task-reward:'||v_assignment.id::text,'Approved platform task reward',auth.uid());
    insert into public.earnings(user_id,wallet_type,source_type,source_id,amount_kobo,status,approved_by,approved_at)
    values(v_assignment.tasker_id,'task','task',v_assignment.id,v_assignment.reward_kobo,'available',auth.uid(),now())
    on conflict(source_type,source_id,user_id) do nothing;
    update public.platform_task_assignments set status='approved',reviewed_at=now(),reviewed_by=auth.uid(),reviewer_note=p_note where id=p_assignment_id;
    update public.platform_tasks set completed_count=completed_count+1,status=case when completed_count+1>=quantity then 'completed' else status end,updated_at=now() where id=v_task.id;
  else
    update public.platform_task_assignments set status='rejected',reviewed_at=now(),reviewed_by=auth.uid(),reviewer_note=coalesce(nullif(trim(p_note),''),'Proof did not meet the task requirements') where id=p_assignment_id;
  end if;
end; $$;

grant execute on function public.claim_platform_task(uuid) to authenticated;
grant execute on function public.submit_platform_task_proof(uuid,text,text,integer) to authenticated;
grant execute on function public.review_platform_task(uuid,boolean,text) to authenticated;

create or replace function public.set_tasker_reward(p_catalog_task_id uuid,p_reward_kobo bigint)
returns void language plpgsql security definer set search_path = public as $$
begin
  if not public.has_role(array['super_admin','manager','task_uploader']::public.app_role[]) then raise exception 'Administrator permission required'; end if;
  if p_reward_kobo<1 then raise exception 'Tasker reward must be greater than zero'; end if;
  update public.task_catalog set tasker_reward_kobo=p_reward_kobo,updated_at=now() where id=p_catalog_task_id;
  if not found then raise exception 'Task catalogue item not found'; end if;
end; $$;
grant execute on function public.set_tasker_reward(uuid,bigint) to authenticated;

create or replace function public.approve_task_submission(p_assignment_id uuid,p_reviewer_note text default null)
returns uuid language plpgsql security definer set search_path = public as $$
declare v_assignment public.task_assignments; v_ledger_id uuid;
begin
  if not public.has_role(array['super_admin','manager','support_admin','task_uploader']::public.app_role[]) then raise exception 'Not authorised to approve task submissions'; end if;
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
  if not public.has_role(array['super_admin','manager','support_admin','task_uploader']::public.app_role[]) then raise exception 'Not authorised to reject task submissions'; end if;
  update public.task_assignments set status='rejected',reviewed_at=now(),reviewed_by=auth.uid(),reviewer_note=p_reason,updated_at=now()
  where id=p_assignment_id and status in ('submitted','under_review');
  if not found then raise exception 'Submission not found or not awaiting review'; end if;
end; $$;

-- Preserve the original referral attribution for the lifetime of the account.
create or replace function public.keep_original_referral_attribution()
returns trigger language plpgsql set search_path = public as $$
begin
  if new.referred_by is distinct from old.referred_by then
    new.referred_by := old.referred_by;
  end if;
  return new;
end; $$;
drop trigger if exists profiles_keep_original_referral on public.profiles;
create trigger profiles_keep_original_referral before update of referred_by on public.profiles
for each row execute function public.keep_original_referral_attribution();

create or replace function public.prevent_referral_identity_changes()
returns trigger language plpgsql set search_path = public as $$
begin
  if new.referrer_id is distinct from old.referrer_id
     or new.referred_user_id is distinct from old.referred_user_id
     or new.referral_code is distinct from old.referral_code then
    raise exception 'Original referral attribution cannot be changed';
  end if;
  return new;
end; $$;
drop trigger if exists referrals_keep_original_identity on public.referrals;
create trigger referrals_keep_original_identity before update on public.referrals
for each row execute function public.prevent_referral_identity_changes();

-- Enable the preloaded advertiser catalogue with a conservative initial tasker reward.
update public.task_catalog set tasker_reward_kobo = greatest(100, round(advertiser_price_kobo * 0.50)::bigint), updated_at=now() where active=true and tasker_reward_kobo=0 and advertiser_price_kobo>0;

-- Keep catalogue reward rates configurable and allow the delegated task team to manage task listings.
drop policy if exists task_catalog_staff_manage on public.task_catalog;
create policy task_catalog_staff_manage on public.task_catalog for all
using (public.has_role(array['super_admin','manager','task_uploader']::public.app_role[]))
with check (public.has_role(array['super_admin','manager','task_uploader']::public.app_role[]));

-- Enforce active subscription in the database, not only in the browser.
create or replace function public.accept_campaign_task(p_campaign_task_id uuid)
returns uuid language plpgsql security definer set search_path = public as $$
declare v_user uuid:=auth.uid(); v_task public.campaign_tasks; v_campaign public.campaigns; v_id uuid; v_taken integer;
begin
  if v_user is null or not public.has_role(array['tasker','customer']::public.app_role[]) then raise exception 'Tasker account required'; end if;
  if not exists(select 1 from public.user_subscriptions s where s.user_id=v_user and s.status='active' and (s.starts_at is null or s.starts_at<=now()) and (s.ends_at is null or s.ends_at>now())) then raise exception 'An active Tasker subscription is required before starting tasks'; end if;
  select * into v_task from public.campaign_tasks where id=p_campaign_task_id for update;
  if not found or v_task.status<>'published' then raise exception 'Task is not available'; end if;
  select * into v_campaign from public.campaigns where id=v_task.campaign_id;
  if v_campaign.status<>'running' or (v_campaign.ends_at is not null and v_campaign.ends_at<now()) then raise exception 'Campaign is not active'; end if;
  if v_task.tasker_reward_kobo<=0 then raise exception 'Task reward has not been configured'; end if;
  select count(*) into v_taken from public.task_assignments where campaign_task_id=p_campaign_task_id and status not in ('rejected','cancelled');
  if v_taken>=v_task.required_quantity then raise exception 'Task quantity has been filled'; end if;
  insert into public.task_assignments(campaign_task_id,tasker_id,reward_kobo,status) values(p_campaign_task_id,v_user,v_task.tasker_reward_kobo,'in_progress') returning id into v_id;
  return v_id;
exception when unique_violation then raise exception 'You have already accepted this task';
end; $$;
revoke all on function public.approve_task_submission(uuid,text) from public, anon;
revoke all on function public.reject_task_submission(uuid,text) from public, anon;
grant execute on function public.approve_task_submission(uuid,text) to authenticated;
grant execute on function public.reject_task_submission(uuid,text) to authenticated;
revoke all on function public.claim_platform_task(uuid) from public, anon;
revoke all on function public.submit_platform_task_proof(uuid,text,text,integer) from public, anon;
revoke all on function public.review_platform_task(uuid,boolean,text) from public, anon;
revoke all on function public.set_tasker_reward(uuid,bigint) from public, anon;
grant execute on function public.claim_platform_task(uuid) to authenticated;
grant execute on function public.submit_platform_task_proof(uuid,text,text,integer) to authenticated;
grant execute on function public.review_platform_task(uuid,boolean,text) to authenticated;
grant execute on function public.set_tasker_reward(uuid,bigint) to authenticated;
commit;
