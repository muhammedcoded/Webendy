-- Unified automatic task rewards for platform and advertiser campaign tasks.
-- Manual review is explicitly opt-in. Evidence-required platform tasks remain review-gated.
begin;

alter table public.campaign_tasks
  add column if not exists manual_review boolean not null default false;

alter table public.platform_tasks
  alter column proof_required set default false;

-- Recover evidence requirements that an earlier migration accidentally conflated
-- with manual_review. Keep the two concepts separate going forward.
update public.platform_tasks
set proof_required = coalesce(proof_required,false)
  or lower(coalesce(task_type,'')) like '%upload%'
  or lower(coalesce(task_type,'')) like '%recording%'
  or lower(coalesce(task_type,'')) like '%record a%'
  or lower(coalesce(task_config->>'requires_upload','false')) in ('true','1','yes')
  or lower(coalesce(task_config->>'proof_required','false')) in ('true','1','yes');

drop function if exists public.sync_campaign_tasks(uuid,uuid[],integer,text,text);
create or replace function public.sync_campaign_tasks(
  p_campaign_id uuid,
  p_task_ids uuid[],
  p_required_quantity integer,
  p_destination_url text,
  p_task_instructions text,
  p_manual_review boolean default false
)
returns void
language plpgsql security definer set search_path=public as $$
declare
  v_task_id uuid;
  v_catalog public.task_catalog;
begin
  if auth.uid() is null or not public.has_role(array['advertiser']::public.app_role[]) then
    raise exception 'Advertiser account required';
  end if;
  if p_required_quantity<1 or p_required_quantity>1000000 then
    raise exception 'Required quantity is outside the permitted range';
  end if;
  if coalesce(array_length(p_task_ids,1),0)>0
     and coalesce(trim(p_destination_url),'')<>''
     and p_destination_url !~* '^https?://' then
    raise exception 'Enter a valid destination URL';
  end if;
  perform 1 from public.campaigns
  where id=p_campaign_id and advertiser_id=auth.uid() and status='draft'
  for update;
  if not found then raise exception 'Editable campaign draft not found'; end if;
  if coalesce(array_length(p_task_ids,1),0)>30 then
    raise exception 'Select no more than 30 task types per campaign';
  end if;

  delete from public.campaign_tasks
  where campaign_id=p_campaign_id
    and (coalesce(array_length(p_task_ids,1),0)=0 or catalog_task_id<>all(p_task_ids));

  foreach v_task_id in array coalesce(p_task_ids,'{}'::uuid[]) loop
    select * into v_catalog from public.task_catalog where id=v_task_id and active=true;
    if not found then raise exception 'One of the selected task types is unavailable'; end if;
    if v_catalog.tasker_reward_kobo<=0 then
      raise exception 'Tasker reward is not configured for %',v_catalog.title;
    end if;

    insert into public.campaign_tasks(
      campaign_id,catalog_task_id,title,task_instructions,destination_url,
      required_quantity,advertiser_unit_price_kobo,tasker_reward_kobo,status,manual_review
    )
    values(
      p_campaign_id,v_catalog.id,v_catalog.title,p_task_instructions,p_destination_url,
      p_required_quantity,v_catalog.advertiser_price_kobo,v_catalog.tasker_reward_kobo,'draft',
      coalesce(p_manual_review,false)
    )
    on conflict(campaign_id,catalog_task_id) do update set
      title=excluded.title,
      task_instructions=excluded.task_instructions,
      destination_url=excluded.destination_url,
      required_quantity=excluded.required_quantity,
      advertiser_unit_price_kobo=excluded.advertiser_unit_price_kobo,
      tasker_reward_kobo=excluded.tasker_reward_kobo,
      manual_review=excluded.manual_review,
      updated_at=now();
  end loop;
end;
$$;

grant execute on function public.sync_campaign_tasks(uuid,uuid[],integer,text,text,boolean) to authenticated;

create or replace function public.complete_campaign_task(
  p_assignment_id uuid,
  p_watched_seconds integer default 0
)
returns uuid
language plpgsql security definer set search_path=public as $$
declare
  v_assignment public.task_assignments;
  v_campaign_task public.campaign_tasks;
  v_campaign public.campaigns;
  v_catalog public.task_catalog;
  v_ledger uuid;
  v_required integer := 0;
  v_watched integer := greatest(0,coalesce(p_watched_seconds,0));
  v_approved integer;
begin
  if auth.uid() is null then raise exception 'Please sign in to complete this task.'; end if;

  select * into v_assignment
  from public.task_assignments
  where id=p_assignment_id and tasker_id=auth.uid()
  for update;
  if not found then raise exception 'Task assignment not found.'; end if;

  if v_assignment.status='approved' then
    select ledger_id into v_ledger
    from public.earnings
    where source_type='task' and source_id=p_assignment_id and user_id=auth.uid();
    if v_ledger is null then raise exception 'This task is approved but its wallet credit is missing. Contact support.'; end if;
    return v_ledger;
  end if;
  if v_assignment.status<>'in_progress' then
    raise exception 'This task has already been submitted or is not available for completion.';
  end if;

  select * into v_campaign_task
  from public.campaign_tasks
  where id=v_assignment.campaign_task_id
  for update;
  if not found then raise exception 'Campaign task not found.'; end if;
  if v_campaign_task.manual_review then
    raise exception 'This campaign requires manual review. Submit it for approval instead.';
  end if;

  select * into v_campaign from public.campaigns where id=v_campaign_task.campaign_id;
  if not found or v_campaign.status<>'running'
     or (v_campaign.ends_at is not null and v_campaign.ends_at<now()) then
    raise exception 'This campaign is no longer active.';
  end if;
  select * into v_catalog from public.task_catalog where id=v_campaign_task.catalog_task_id;
  if not found then raise exception 'Task type not found.'; end if;

  v_required := case
    when lower(v_catalog.task_type) like '%website%' or lower(v_catalog.task_type) like '%blog_view%' or lower(v_catalog.task_type) like '%landing_page%' then 10
    when lower(v_catalog.task_type) like '%tiktok_view%' then 30
    when lower(v_catalog.task_type) like '%youtube_view%' or lower(v_catalog.task_type) like '%watch_hour%' then 20
    when lower(v_catalog.task_type) like '%spotify%' then 20
    else 0
  end;

  if v_watched<v_required then
    raise exception 'Please complete the required task duration before claiming your reward.';
  end if;
  if extract(epoch from (now()-v_assignment.created_at))<v_required then
    raise exception 'Please complete the required task duration before claiming your reward.';
  end if;
  if v_assignment.reward_kobo<=0 then raise exception 'This task has no configured reward.'; end if;

  select approved_quantity into v_approved
  from public.campaign_tasks where id=v_campaign_task.id;
  if v_approved>=v_campaign_task.required_quantity then
    raise exception 'This campaign task has reached its completion limit.';
  end if;

  update public.task_assignments
  set status='approved',
      reviewed_at=now(),
      reviewer_note='Automatically completed. Reward credited to Task Wallet.',
      updated_at=now()
  where id=p_assignment_id;

  v_ledger:=public.credit_wallet(
    v_assignment.tasker_id,'task',v_assignment.reward_kobo,
    'task_reward','campaign_task',p_assignment_id,
    'task-reward:'||p_assignment_id::text,
    'Completed advertiser campaign task reward',auth.uid()
  );

  insert into public.earnings(
    user_id,wallet_type,source_type,source_id,amount_kobo,status,
    approved_by,approved_at,ledger_id
  )
  values(
    v_assignment.tasker_id,'task','task',p_assignment_id,v_assignment.reward_kobo,
    'available',null,now(),v_ledger
  )
  on conflict(source_type,source_id,user_id) do update
    set status='available',ledger_id=excluded.ledger_id,approved_at=excluded.approved_at;

  update public.campaign_tasks
  set approved_quantity=approved_quantity+1,updated_at=now()
  where id=v_campaign_task.id;

  return v_ledger;
end;
$$;

revoke all on function public.complete_campaign_task(uuid,integer) from public,anon;
grant execute on function public.complete_campaign_task(uuid,integer) to authenticated;

-- Platform task completion uses the same wallet ledger and idempotency protections.
create or replace function public.complete_platform_task(
  p_assignment_id uuid,
  p_watched_seconds integer default 0
)
returns uuid
language plpgsql security definer set search_path=public as $$
declare
  v_assignment public.platform_task_assignments;
  v_task public.platform_tasks;
  v_ledger uuid;
  v_required integer;
  v_watched integer := greatest(0,coalesce(p_watched_seconds,0));
  v_manual_review boolean;
begin
  if auth.uid() is null then raise exception 'Please sign in to complete this task.'; end if;

  select * into v_assignment from public.platform_task_assignments
  where id=p_assignment_id and tasker_id=auth.uid() for update;
  if not found then raise exception 'Task assignment not found.'; end if;

  if v_assignment.status='approved' then
    select ledger_id into v_ledger from public.earnings
    where source_type='task' and source_id=p_assignment_id and user_id=auth.uid();
    if v_ledger is null then raise exception 'This task is marked completed but its wallet credit is missing. Contact support.'; end if;
    return v_ledger;
  end if;
  if v_assignment.status<>'in_progress' then
    raise exception 'This task has already been submitted or completed.';
  end if;

  select * into v_task from public.platform_tasks where id=v_assignment.task_id for update;
  if not found then raise exception 'This task is no longer available.'; end if;

  v_manual_review := lower(coalesce(v_task.task_config->>'manual_review','false')) in ('true','1','yes');
  if v_manual_review or coalesce(v_task.proof_required,false)
     or lower(coalesce(v_task.task_type,'')) like '%upload%'
     or lower(coalesce(v_task.task_type,'')) like '%recording%'
     or lower(coalesce(v_task.task_type,'')) like '%record a%' then
    raise exception 'This task requires proof and staff review.';
  end if;

  v_required := case
    when lower(coalesce(v_task.task_type,'')) like '%website%' then 10
    when lower(coalesce(v_task.task_type,'')) like '%tiktok%' then greatest(30,coalesce(v_task.minimum_watch_seconds,30))
    else greatest(0,coalesce(v_task.minimum_watch_seconds,0))
  end;

  if v_watched<v_required then raise exception 'The required task duration has not been completed.'; end if;
  if extract(epoch from (now()-v_assignment.created_at))<v_required then
    raise exception 'Please complete the required task duration before claiming your reward.';
  end if;
  if v_task.status not in ('active','completed') then raise exception 'This task is no longer active.'; end if;
  if coalesce(v_task.completed_count,0)>=coalesce(v_task.quantity,0) then
    raise exception 'This task has reached its completion limit.';
  end if;
  if v_assignment.reward_kobo<=0 then raise exception 'This task has no configured reward.'; end if;

  update public.platform_task_assignments
  set status='approved',
      watched_seconds=greatest(v_watched,coalesce(watched_seconds,0)),
      reviewed_at=now(),
      reviewer_note='Automatically completed. Reward credited to Task Wallet.',
      updated_at=now()
  where id=p_assignment_id;

  v_ledger:=public.credit_wallet(
    v_assignment.tasker_id,'task',v_assignment.reward_kobo,
    'task_reward','platform_task',p_assignment_id,
    'platform-task-reward:'||p_assignment_id::text,
    'Completed Webendy platform task reward',auth.uid()
  );

  insert into public.earnings(
    user_id,wallet_type,source_type,source_id,amount_kobo,status,
    approved_by,approved_at,ledger_id
  )
  values(
    v_assignment.tasker_id,'task','task',p_assignment_id,v_assignment.reward_kobo,
    'available',null,now(),v_ledger
  )
  on conflict(source_type,source_id,user_id) do update
    set status='available',ledger_id=excluded.ledger_id,approved_at=excluded.approved_at;

  update public.platform_tasks
  set completed_count=completed_count+1,
      status=case when completed_count+1>=quantity then 'completed' else status end,
      updated_at=now()
  where id=v_task.id;

  return v_ledger;
end;
$$;

revoke all on function public.complete_platform_task(uuid,integer) from public,anon;
grant execute on function public.complete_platform_task(uuid,integer) to authenticated;



-- Reconcile previously approved assignments that were missing an earnings row
-- or ledger link. Stable idempotency keys make this safe to run more than once.
do $$
declare
  r record;
  v_ledger uuid;
begin
  for r in
    select a.id,a.tasker_id,a.reward_kobo
    from public.platform_task_assignments a
    where a.status='approved' and a.reward_kobo>0
  loop
    v_ledger:=public.credit_wallet(
      r.tasker_id,'task',r.reward_kobo,'task_reward','platform_task',r.id,
      'platform-task-reward:'||r.id::text,
      'Reconciled approved Webendy platform task reward',null
    );
    insert into public.earnings(user_id,wallet_type,source_type,source_id,amount_kobo,status,approved_at,ledger_id)
    values(r.tasker_id,'task','task',r.id,r.reward_kobo,'available',now(),v_ledger)
    on conflict(source_type,source_id,user_id) do update
      set status='available',ledger_id=excluded.ledger_id,
          approved_at=coalesce(earnings.approved_at,excluded.approved_at);
  end loop;

  for r in
    select a.id,a.tasker_id,a.reward_kobo
    from public.task_assignments a
    where a.status='approved' and a.reward_kobo>0
  loop
    v_ledger:=public.credit_wallet(
      r.tasker_id,'task',r.reward_kobo,'task_reward','campaign_task',r.id,
      'task-reward:'||r.id::text,
      'Reconciled approved advertiser campaign task reward',null
    );
    insert into public.earnings(user_id,wallet_type,source_type,source_id,amount_kobo,status,approved_at,ledger_id)
    values(r.tasker_id,'task','task',r.id,r.reward_kobo,'available',now(),v_ledger)
    on conflict(source_type,source_id,user_id) do update
      set status='available',ledger_id=excluded.ledger_id,
          approved_at=coalesce(earnings.approved_at,excluded.approved_at);
  end loop;
end;
$$;

-- Enforce the current three-accepted-tasks-per-Lagos-day limit across both
-- campaign and platform tasks, even when the two claim RPCs run concurrently.
create or replace function public.enforce_three_daily_task_assignments()
returns trigger
language plpgsql security definer set search_path=public as $$
declare
  v_count integer;
  v_today date := (now() at time zone 'Africa/Lagos')::date;
begin
  perform 1 from public.profiles where id=new.tasker_id for update;
  select
    (select count(*) from public.platform_task_assignments a
      where a.tasker_id=new.tasker_id
        and (a.created_at at time zone 'Africa/Lagos')::date=v_today
        and a.status in ('in_progress','submitted','under_review','approved'))
    +
    (select count(*) from public.task_assignments a
      where a.tasker_id=new.tasker_id
        and (a.created_at at time zone 'Africa/Lagos')::date=v_today
        and a.status in ('in_progress','submitted','under_review','approved'))
  into v_count;

  if v_count>=3 then
    raise exception 'You can accept a maximum of three tasks per day.';
  end if;
  return new;
end;
$$;

drop trigger if exists enforce_platform_task_daily_limit on public.platform_task_assignments;
create trigger enforce_platform_task_daily_limit
before insert on public.platform_task_assignments
for each row execute function public.enforce_three_daily_task_assignments();

drop trigger if exists enforce_campaign_task_daily_limit on public.task_assignments;
create trigger enforce_campaign_task_daily_limit
before insert on public.task_assignments
for each row execute function public.enforce_three_daily_task_assignments();

commit;
