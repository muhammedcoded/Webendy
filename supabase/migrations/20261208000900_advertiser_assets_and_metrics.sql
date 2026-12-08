begin;
alter table public.campaigns add column if not exists spent_kobo bigint not null default 0 check(spent_kobo>=0);
alter table public.campaigns add column if not exists approved_actions bigint not null default 0 check(approved_actions>=0);
create table if not exists public.advertiser_assets (
 id uuid primary key default gen_random_uuid(),
 advertiser_id uuid not null references public.profiles(id) on delete cascade,
 asset_type text not null check(asset_type in ('product','service','event')),
 name text not null,
 destination_url text not null,
 description text,
 status text not null default 'active' check(status in ('active','archived')),
 created_at timestamptz not null default now(),
 updated_at timestamptz not null default now()
);
alter table public.advertiser_assets enable row level security;
create policy advertiser_assets_owner_read on public.advertiser_assets for select using(advertiser_id=auth.uid() or public.is_staff());
create policy advertiser_assets_owner_manage on public.advertiser_assets for all using(advertiser_id=auth.uid() or public.has_role(array['super_admin','manager']::public.app_role[])) with check(advertiser_id=auth.uid() or public.has_role(array['super_admin','manager']::public.app_role[]));
grant select,insert,update,delete on public.advertiser_assets to authenticated;

create table if not exists public.campaign_daily_metrics (
 id uuid primary key default gen_random_uuid(),
 campaign_id uuid not null references public.campaigns(id) on delete cascade,
 metric_date date not null default current_date,
 approved_actions integer not null default 0,
 advertiser_spend_kobo bigint not null default 0,
 created_at timestamptz not null default now(),
 unique(campaign_id,metric_date)
);
alter table public.campaign_daily_metrics enable row level security;
create policy campaign_metrics_owner_or_staff on public.campaign_daily_metrics for select using(exists(select 1 from public.campaigns c where c.id=campaign_id and (c.advertiser_id=auth.uid() or public.is_staff())));
grant select on public.campaign_daily_metrics to authenticated;

create or replace function public.approve_task_submission(p_assignment_id uuid,p_reviewer_note text default null)
returns uuid language plpgsql security definer set search_path = public as $$
declare v_assignment public.task_assignments; v_ledger_id uuid; v_earning_id uuid; v_unit_price bigint;
begin
  if not public.has_role(array['super_admin','manager','support_admin']::public.app_role[]) then raise exception 'Not authorised to approve task submissions'; end if;
  select * into v_assignment from public.task_assignments where id=p_assignment_id for update;
  if not found then raise exception 'Task submission not found'; end if;
  if v_assignment.status='approved' then select ledger_id into v_ledger_id from public.earnings where source_type='task' and source_id=p_assignment_id and user_id=v_assignment.tasker_id; return v_ledger_id; end if;
  if v_assignment.status not in ('submitted','under_review') then raise exception 'Submission is not awaiting review'; end if;
  select advertiser_unit_price_kobo into v_unit_price from public.campaign_tasks where id=v_assignment.campaign_task_id;
  update public.task_assignments set status='approved',reviewed_at=now(),reviewed_by=auth.uid(),reviewer_note=p_reviewer_note,updated_at=now() where id=p_assignment_id;
  v_ledger_id:=public.credit_wallet(v_assignment.tasker_id,'task',v_assignment.reward_kobo,'task_reward','task_assignment',p_assignment_id,'task-reward:'||p_assignment_id::text,'Approved task reward',auth.uid());
  insert into public.earnings(user_id,wallet_type,source_type,source_id,amount_kobo,status,approved_by,approved_at,ledger_id)
  values(v_assignment.tasker_id,'task','task',p_assignment_id,v_assignment.reward_kobo,'available',auth.uid(),now(),v_ledger_id)
  on conflict(source_type,source_id,user_id) do update set status='available',ledger_id=excluded.ledger_id;
  update public.campaign_tasks set approved_quantity=approved_quantity+1,updated_at=now() where id=v_assignment.campaign_task_id;
  update public.campaigns c set approved_actions=approved_actions+1,spent_kobo=spent_kobo+coalesce(v_unit_price,0),updated_at=now()
  from public.campaign_tasks ct where ct.id=v_assignment.campaign_task_id and c.id=ct.campaign_id;
  insert into public.campaign_daily_metrics(campaign_id,metric_date,approved_actions,advertiser_spend_kobo)
  select ct.campaign_id,current_date,1,coalesce(v_unit_price,0) from public.campaign_tasks ct where ct.id=v_assignment.campaign_task_id
  on conflict(campaign_id,metric_date) do update set approved_actions=public.campaign_daily_metrics.approved_actions+1,advertiser_spend_kobo=public.campaign_daily_metrics.advertiser_spend_kobo+excluded.advertiser_spend_kobo;
  return v_ledger_id;
end; $$;
commit;
