-- Webendy task completion and VTU wallet consistency repair.
-- Keeps task rewards, affiliate rewards and real-money VTU purchases in distinct wallets.
begin;

-- The accepted product rule is five tasks per Tasker per Lagos calendar day.
-- Enforce it across platform and advertiser campaign assignments, including concurrent claims.
create or replace function public.enforce_five_daily_task_assignments()
returns trigger
language plpgsql
security definer
set search_path = public
as $$
declare
  v_count integer;
  v_today date := (now() at time zone 'Africa/Lagos')::date;
begin
  perform 1 from public.profiles where id = new.tasker_id for update;

  select
    (select count(*) from public.platform_task_assignments a
      where a.tasker_id = new.tasker_id
        and (a.created_at at time zone 'Africa/Lagos')::date = v_today
        and a.status in ('in_progress','submitted','approved'))
    +
    (select count(*) from public.task_assignments a
      where a.tasker_id = new.tasker_id
        and (a.created_at at time zone 'Africa/Lagos')::date = v_today
        and a.status in ('in_progress','submitted','under_review','approved'))
  into v_count;

  if v_count >= 5 then
    raise exception 'You can accept a maximum of five tasks per day.';
  end if;
  return new;
end;
$$;

drop trigger if exists enforce_platform_task_daily_limit on public.platform_task_assignments;
create trigger enforce_platform_task_daily_limit
before insert on public.platform_task_assignments
for each row execute function public.enforce_five_daily_task_assignments();

drop trigger if exists enforce_campaign_task_daily_limit on public.task_assignments;
create trigger enforce_campaign_task_daily_limit
before insert on public.task_assignments
for each row execute function public.enforce_five_daily_task_assignments();

-- Persist media progress so a refresh/reopen does not discard valid watched time.
create or replace function public.record_platform_task_progress(
  p_assignment_id uuid,
  p_watched_seconds integer
)
returns integer
language plpgsql
security definer
set search_path = public
as $$
declare
  v_assignment public.platform_task_assignments;
  v_seconds integer := greatest(0, least(coalesce(p_watched_seconds, 0), 86400));
begin
  if auth.uid() is null then raise exception 'Please sign in.'; end if;
  select * into v_assignment
  from public.platform_task_assignments
  where id = p_assignment_id and tasker_id = auth.uid()
  for update;
  if not found then raise exception 'Task assignment not found.'; end if;
  if v_assignment.status <> 'in_progress' then
    return coalesce(v_assignment.watched_seconds, 0);
  end if;
  update public.platform_task_assignments
  set watched_seconds = greatest(coalesce(watched_seconds, 0), v_seconds),
      updated_at = now()
  where id = p_assignment_id
  returning watched_seconds into v_seconds;
  return v_seconds;
end;
$$;
revoke all on function public.record_platform_task_progress(uuid,integer) from public, anon;
grant execute on function public.record_platform_task_progress(uuid,integer) to authenticated;

-- Completion uses the greater of the client-reported and server-persisted playback progress.
-- The assignment, earnings row and wallet ledger credit commit or roll back together.
create or replace function public.complete_platform_task(
  p_assignment_id uuid,
  p_watched_seconds integer default 0
)
returns uuid
language plpgsql
security definer
set search_path = public
as $$
declare
  v_assignment public.platform_task_assignments;
  v_task public.platform_tasks;
  v_ledger uuid;
  v_required integer;
  v_watched integer;
  v_manual_review boolean;
begin
  if auth.uid() is null then raise exception 'Please sign in to complete this task.'; end if;

  select * into v_assignment
  from public.platform_task_assignments
  where id = p_assignment_id and tasker_id = auth.uid()
  for update;
  if not found then raise exception 'Task assignment not found.'; end if;

  if v_assignment.status = 'approved' then
    select ledger_id into v_ledger
    from public.earnings
    where source_type = 'task' and source_id = p_assignment_id and user_id = auth.uid();
    if v_ledger is null then
      raise exception 'This task is approved but its wallet credit is missing. Contact support.';
    end if;
    return v_ledger;
  end if;
  if v_assignment.status <> 'in_progress' then
    raise exception 'This task has already been submitted or completed.';
  end if;

  v_watched := greatest(
    0,
    coalesce(p_watched_seconds, 0),
    coalesce(v_assignment.watched_seconds, 0)
  );

  select * into v_task
  from public.platform_tasks
  where id = v_assignment.task_id
  for update;
  if not found then raise exception 'This task is no longer available.'; end if;

  v_manual_review := lower(coalesce(v_task.task_config->>'manual_review', 'false')) in ('true','1','yes');
  if v_manual_review or coalesce(v_task.proof_required, false)
     or lower(coalesce(v_task.task_type, '')) like '%upload%'
     or lower(coalesce(v_task.task_type, '')) like '%recording%'
     or lower(coalesce(v_task.task_type, '')) like '%record a%' then
    raise exception 'This task requires proof and staff review.';
  end if;

  v_required := case
    when lower(coalesce(v_task.task_type, '')) like '%website%' then greatest(1, coalesce(nullif(v_task.task_config->>'wait_seconds', '')::integer, v_task.minimum_watch_seconds, 10))
    when lower(coalesce(v_task.task_type, '')) like '%tiktok%' then greatest(30, coalesce(v_task.minimum_watch_seconds, 30))
    else greatest(0, coalesce(v_task.minimum_watch_seconds, 0))
  end;

  if v_watched < v_required then
    raise exception 'The required task duration has not been completed. Watched: %; required: %.', v_watched, v_required;
  end if;
  if extract(epoch from (now() - v_assignment.created_at)) < v_required then
    raise exception 'Please complete the required task duration before claiming your reward.';
  end if;
  if v_task.status not in ('active','completed') then raise exception 'This task is no longer active.'; end if;
  if coalesce(v_task.completed_count, 0) >= coalesce(v_task.quantity, 0) then
    raise exception 'This task has reached its completion limit.';
  end if;
  if v_assignment.reward_kobo <= 0 then raise exception 'This task has no configured reward.'; end if;

  v_ledger := public.credit_wallet(
    v_assignment.tasker_id, 'task', v_assignment.reward_kobo,
    'task_reward', 'platform_task', p_assignment_id,
    'platform-task-reward:' || p_assignment_id::text,
    'Completed Webendy platform task reward', auth.uid()
  );

  insert into public.earnings(
    user_id, wallet_type, source_type, source_id, amount_kobo,
    remaining_amount_kobo, status, approved_by, approved_at, ledger_id
  )
  values(
    v_assignment.tasker_id, 'task', 'task', p_assignment_id,
    v_assignment.reward_kobo, v_assignment.reward_kobo,
    'available', null, now(), v_ledger
  )
  on conflict(source_type, source_id, user_id) do update
    set amount_kobo = excluded.amount_kobo,
        ledger_id = coalesce(earnings.ledger_id, excluded.ledger_id),
        approved_at = coalesce(earnings.approved_at, excluded.approved_at);

  update public.platform_task_assignments
  set status = 'approved',
      watched_seconds = greatest(coalesce(watched_seconds, 0), v_watched),
      reviewed_at = now(),
      reviewer_note = 'Automatically completed. Reward credited to Task Wallet.',
      updated_at = now()
  where id = p_assignment_id;

  update public.platform_tasks
  set completed_count = completed_count + 1,
      status = case when completed_count + 1 >= quantity then 'completed' else status end,
      updated_at = now()
  where id = v_task.id;

  return v_ledger;
end;
$$;
revoke all on function public.complete_platform_task(uuid,integer) from public, anon;
grant execute on function public.complete_platform_task(uuid,integer) to authenticated;


-- Repair earnings rows created by earlier completion functions. The withdrawal
-- allocator consumes remaining_amount_kobo, not amount_kobo. Reconstruct the
-- outstanding amount from allocations without restoring amounts already paid
-- or currently reserved by a pending withdrawal.
update public.earnings e
set remaining_amount_kobo = greatest(
      0,
      e.amount_kobo - coalesce((
        select sum(a.amount_kobo)
        from public.withdrawal_earning_allocations a
        where a.earning_id = e.id and a.status in ('pending','paid')
      ), 0)
    ),
    status = case
      when e.amount_kobo - coalesce((
        select sum(a.amount_kobo)
        from public.withdrawal_earning_allocations a
        where a.earning_id = e.id and a.status in ('pending','paid')
      ), 0) > 0 then 'available'
      when exists (
        select 1 from public.withdrawal_earning_allocations a
        where a.earning_id = e.id and a.status = 'pending'
      ) then 'processing'
      when exists (
        select 1 from public.withdrawal_earning_allocations a
        where a.earning_id = e.id and a.status = 'paid'
      ) then 'paid'
      else 'available'
    end
where e.wallet_type in ('task','affiliate')
  and e.status in ('available','processing')
  and e.remaining_amount_kobo = 0;

-- Campaign auto-completion follows the same accounting path as staff approval:
-- one Task Wallet credit, one available earnings amount, and campaign spend metrics.
create or replace function public.complete_campaign_task(
  p_assignment_id uuid,
  p_watched_seconds integer default 0
)
returns uuid
language plpgsql
security definer
set search_path = public
as $$
declare
  v_assignment public.task_assignments;
  v_campaign_task public.campaign_tasks;
  v_campaign public.campaigns;
  v_catalog public.task_catalog;
  v_ledger uuid;
  v_required integer := 0;
  v_watched integer := greatest(0, coalesce(p_watched_seconds, 0));
  v_approved integer;
  v_unit_price bigint;
begin
  if auth.uid() is null then raise exception 'Please sign in to complete this task.'; end if;

  select * into v_assignment
  from public.task_assignments
  where id = p_assignment_id and tasker_id = auth.uid()
  for update;
  if not found then raise exception 'Task assignment not found.'; end if;

  if v_assignment.status = 'approved' then
    select ledger_id into v_ledger
    from public.earnings
    where source_type = 'task' and source_id = p_assignment_id and user_id = auth.uid();
    if v_ledger is null then raise exception 'This task is approved but its wallet credit is missing. Contact support.'; end if;
    return v_ledger;
  end if;
  if v_assignment.status <> 'in_progress' then
    raise exception 'This task has already been submitted or is not available for completion.';
  end if;

  select * into v_campaign_task
  from public.campaign_tasks
  where id = v_assignment.campaign_task_id
  for update;
  if not found then raise exception 'Campaign task not found.'; end if;
  if v_campaign_task.manual_review then
    raise exception 'This campaign requires manual review. Submit it for approval instead.';
  end if;

  select * into v_campaign from public.campaigns where id = v_campaign_task.campaign_id;
  if not found or v_campaign.status <> 'running'
     or (v_campaign.ends_at is not null and v_campaign.ends_at < now()) then
    raise exception 'This campaign is no longer active.';
  end if;
  select * into v_catalog from public.task_catalog where id = v_campaign_task.catalog_task_id;
  if not found then raise exception 'Task type not found.'; end if;

  v_required := case
    when lower(v_catalog.task_type) like '%website%'
      or lower(v_catalog.task_type) like '%blog_view%'
      or lower(v_catalog.task_type) like '%landing_page%' then 10
    when lower(v_catalog.task_type) like '%tiktok_view%' then 30
    when lower(v_catalog.task_type) like '%youtube_view%'
      or lower(v_catalog.task_type) like '%watch_hour%' then 20
    when lower(v_catalog.task_type) like '%spotify%' then 20
    else 0
  end;

  if v_watched < v_required
     or extract(epoch from (now() - v_assignment.created_at)) < v_required then
    raise exception 'Please complete the required task duration before claiming your reward.';
  end if;
  if v_assignment.reward_kobo <= 0 then raise exception 'This task has no configured reward.'; end if;

  select approved_quantity, advertiser_unit_price_kobo
    into v_approved, v_unit_price
  from public.campaign_tasks
  where id = v_campaign_task.id;
  if v_approved >= v_campaign_task.required_quantity then
    raise exception 'This campaign task has reached its completion limit.';
  end if;

  v_ledger := public.credit_wallet(
    v_assignment.tasker_id, 'task', v_assignment.reward_kobo,
    'task_reward', 'campaign_task', p_assignment_id,
    'task-reward:' || p_assignment_id::text,
    'Completed advertiser campaign task reward', auth.uid()
  );

  insert into public.earnings(
    user_id, wallet_type, source_type, source_id, amount_kobo,
    remaining_amount_kobo, status, approved_by, approved_at, ledger_id
  )
  values(
    v_assignment.tasker_id, 'task', 'task', p_assignment_id,
    v_assignment.reward_kobo, v_assignment.reward_kobo,
    'available', null, now(), v_ledger
  )
  on conflict(source_type, source_id, user_id) do update
    set ledger_id = coalesce(earnings.ledger_id, excluded.ledger_id);

  update public.task_assignments
  set status = 'approved',
      reviewed_at = now(),
      reviewer_note = 'Automatically completed. Reward credited to Task Wallet.',
      updated_at = now()
  where id = p_assignment_id;

  update public.campaign_tasks
  set approved_quantity = approved_quantity + 1, updated_at = now()
  where id = v_campaign_task.id;

  update public.campaigns
  set approved_actions = approved_actions + 1,
      spent_kobo = spent_kobo + coalesce(v_unit_price, 0),
      updated_at = now()
  where id = v_campaign.id;

  insert into public.campaign_daily_metrics(
    campaign_id, metric_date, approved_actions, advertiser_spend_kobo
  )
  values(v_campaign.id, current_date, 1, coalesce(v_unit_price, 0))
  on conflict(campaign_id, metric_date) do update
    set approved_actions = public.campaign_daily_metrics.approved_actions + 1,
        advertiser_spend_kobo = public.campaign_daily_metrics.advertiser_spend_kobo + excluded.advertiser_spend_kobo;

  return v_ledger;
end;
$$;
revoke all on function public.complete_campaign_task(uuid,integer) from public, anon;
grant execute on function public.complete_campaign_task(uuid,integer) to authenticated;

-- Staff-approved campaign submissions must initialize the remaining withdrawable
-- amount too. Keep the existing campaign spend/metrics accounting intact.
create or replace function public.approve_task_submission(
  p_assignment_id uuid,
  p_reviewer_note text default null
)
returns uuid
language plpgsql
security definer
set search_path = public
as $$
declare
  v_assignment public.task_assignments;
  v_ledger_id uuid;
  v_unit_price bigint;
begin
  if not public.has_role(array['super_admin','manager','support_admin']::public.app_role[]) then
    raise exception 'Not authorised to approve task submissions';
  end if;
  select * into v_assignment from public.task_assignments where id = p_assignment_id for update;
  if not found then raise exception 'Task submission not found'; end if;
  if v_assignment.status = 'approved' then
    select ledger_id into v_ledger_id from public.earnings
    where source_type = 'task' and source_id = p_assignment_id and user_id = v_assignment.tasker_id;
    return v_ledger_id;
  end if;
  if v_assignment.status not in ('submitted','under_review') then
    raise exception 'Submission is not awaiting review';
  end if;

  select advertiser_unit_price_kobo into v_unit_price
  from public.campaign_tasks where id = v_assignment.campaign_task_id;
  v_ledger_id := public.credit_wallet(
    v_assignment.tasker_id, 'task', v_assignment.reward_kobo,
    'task_reward', 'task_assignment', p_assignment_id,
    'task-reward:' || p_assignment_id::text, 'Approved task reward', auth.uid()
  );
  insert into public.earnings(
    user_id, wallet_type, source_type, source_id, amount_kobo,
    remaining_amount_kobo, status, approved_by, approved_at, ledger_id
  )
  values(
    v_assignment.tasker_id, 'task', 'task', p_assignment_id,
    v_assignment.reward_kobo, v_assignment.reward_kobo,
    'available', auth.uid(), now(), v_ledger_id
  )
  on conflict(source_type, source_id, user_id) do update
    set ledger_id = coalesce(earnings.ledger_id, excluded.ledger_id);

  update public.task_assignments
  set status = 'approved', reviewed_at = now(), reviewed_by = auth.uid(),
      reviewer_note = p_reviewer_note, updated_at = now()
  where id = p_assignment_id;

  update public.campaign_tasks
  set approved_quantity = approved_quantity + 1, updated_at = now()
  where id = v_assignment.campaign_task_id;
  update public.campaigns c
  set approved_actions = approved_actions + 1,
      spent_kobo = spent_kobo + coalesce(v_unit_price, 0),
      updated_at = now()
  from public.campaign_tasks ct
  where ct.id = v_assignment.campaign_task_id and c.id = ct.campaign_id;
  insert into public.campaign_daily_metrics(
    campaign_id, metric_date, approved_actions, advertiser_spend_kobo
  )
  select ct.campaign_id, current_date, 1, coalesce(v_unit_price, 0)
  from public.campaign_tasks ct where ct.id = v_assignment.campaign_task_id
  on conflict(campaign_id, metric_date) do update
    set approved_actions = public.campaign_daily_metrics.approved_actions + 1,
        advertiser_spend_kobo = public.campaign_daily_metrics.advertiser_spend_kobo + excluded.advertiser_spend_kobo;
  insert into public.audit_logs(actor_id, action, entity_type, entity_id, after_data)
  values(auth.uid(), 'task_submission_approved', 'task_assignment', p_assignment_id::text,
    jsonb_build_object('tasker_id', v_assignment.tasker_id, 'reward_kobo', v_assignment.reward_kobo, 'ledger_id', v_ledger_id));
  return v_ledger_id;
end;
$$;

-- The existing production function has a different return type. PostgreSQL cannot
-- change a function return type with CREATE OR REPLACE, so drop this exact signature
-- first, then recreate it below. Its execute grants are restored after creation.
drop function if exists public.review_platform_task(uuid, boolean, text);

-- Staff-approved platform submissions also need a withdrawable earnings amount.
create function public.review_platform_task(
  p_assignment_id uuid,
  p_approve boolean,
  p_note text default null
)
returns uuid
language plpgsql
security definer
set search_path = public
as $$
declare
  v_assignment public.platform_task_assignments;
  v_task public.platform_tasks;
  v_ledger uuid;
begin
  if not public.has_role(array['super_admin','task_uploader','manager']::public.app_role[]) then
    raise exception 'You are not authorised to review platform tasks.';
  end if;
  select * into v_assignment from public.platform_task_assignments where id = p_assignment_id for update;
  if not found then raise exception 'Task submission not found.'; end if;
  if v_assignment.status = 'approved' then
    select ledger_id into v_ledger from public.earnings
    where source_type = 'task' and source_id = p_assignment_id and user_id = v_assignment.tasker_id;
    return v_ledger;
  end if;
  if v_assignment.status <> 'submitted' then
    raise exception 'This submission is not awaiting review.';
  end if;
  select * into v_task from public.platform_tasks where id = v_assignment.task_id for update;

  if p_approve then
    if v_task.completed_count >= v_task.quantity then
      raise exception 'The task completion limit has been reached.';
    end if;
    v_ledger := public.credit_wallet(
      v_assignment.tasker_id, 'task', v_assignment.reward_kobo,
      'task_reward', 'platform_task', p_assignment_id,
      'platform-task-reward:' || p_assignment_id::text,
      'Approved Webendy platform task reward', auth.uid()
    );
    insert into public.earnings(
      user_id, wallet_type, source_type, source_id, amount_kobo,
      remaining_amount_kobo, status, approved_by, approved_at, ledger_id
    )
    values(
      v_assignment.tasker_id, 'task', 'task', p_assignment_id,
      v_assignment.reward_kobo, v_assignment.reward_kobo,
      'available', auth.uid(), now(), v_ledger
    )
    on conflict(source_type, source_id, user_id) do update
      set ledger_id = coalesce(earnings.ledger_id, excluded.ledger_id);

    update public.platform_task_assignments
    set status = 'approved', reviewed_at = now(), reviewed_by = auth.uid(),
        reviewer_note = p_note, updated_at = now()
    where id = p_assignment_id;
    update public.platform_tasks
    set completed_count = completed_count + 1,
        status = case when completed_count + 1 >= quantity then 'completed' else status end,
        updated_at = now()
    where id = v_task.id;
    return v_ledger;
  end if;

  update public.platform_task_assignments
  set status = 'rejected', reviewed_at = now(), reviewed_by = auth.uid(),
      reviewer_note = coalesce(nullif(trim(p_note), ''), 'Proof did not meet the task requirements.'),
      updated_at = now()
  where id = p_assignment_id;
  return null;
end;
$$;
revoke all on function public.review_platform_task(uuid,boolean,text) from public, anon;
grant execute on function public.review_platform_task(uuid,boolean,text) to authenticated;

-- Reassert the production VTU contract: airtime/data purchases use the cash wallet,
-- never the task-reward wallet or affiliate wallet. Wallet functions provide idempotency.
insert into public.wallets(user_id, wallet_type)
select id, 'cash'::public.wallet_type
from public.profiles
where primary_role in ('tasker','customer')
on conflict(user_id, wallet_type) do nothing;

create or replace function public.vtu_reserve_order(
  p_service_type text,
  p_network_name text,
  p_network_id text,
  p_phone text,
  p_amount_kobo bigint,
  p_plan_code text,
  p_plan_name text,
  p_request_id text
)
returns uuid
language plpgsql
security definer
set search_path = public
as $$
declare
  v_user uuid := auth.uid();
  v_order uuid;
  v_existing public.vtu_orders;
  v_enabled boolean;
  v_networks jsonb;
begin
  if v_user is null or not public.has_role(array['tasker']::public.app_role[]) then
    raise exception 'Tasker account required';
  end if;
  if exists(select 1 from public.profiles where id = v_user and account_status <> 'active') then
    raise exception 'Your account is not active for purchases';
  end if;
  if p_service_type not in ('airtime','data') then raise exception 'Invalid VTU service'; end if;
  if p_phone !~ '^0[789][01][0-9]{8}$' then raise exception 'Enter a valid Nigerian mobile number'; end if;
  if p_amount_kobo < 5000 then raise exception 'Minimum purchase amount is ₦50'; end if;
  if coalesce(trim(p_request_id), '') = '' then raise exception 'A purchase request reference is required'; end if;

  select * into v_existing from public.vtu_orders where request_id = p_request_id;
  if found then
    if v_existing.user_id = v_user then return v_existing.id; end if;
    raise exception 'Duplicate purchase request';
  end if;

  select coalesce((value #>> '{}')::boolean, false)
    into v_enabled from public.platform_settings where key = 'vtu_enabled';
  if not coalesce(v_enabled, false) then raise exception 'Airtime and data purchases are temporarily unavailable'; end if;
  select value into v_networks from public.platform_settings where key = 'vtu_networks';
  if coalesce((v_networks ->> p_network_id)::boolean, false) = false then
    raise exception 'This network is currently unavailable';
  end if;

  insert into public.wallets(user_id, wallet_type)
  values(v_user, 'cash')
  on conflict(user_id, wallet_type) do nothing;

  insert into public.vtu_orders(
    user_id, service_type, network_name, network_id, recipient_phone,
    amount_kobo, data_plan_code, data_plan_name, request_id
  )
  values(
    v_user, p_service_type, p_network_name, p_network_id, p_phone,
    p_amount_kobo, p_plan_code, p_plan_name, p_request_id
  )
  returning id into v_order;

  perform public.debit_wallet(
    v_user, 'cash', p_amount_kobo,
    'vtu_purchase', 'vtu', v_order,
    'vtu-reserve:' || p_request_id,
    'Airtime/data purchase reservation', v_user
  );

  return v_order;
end;
$$;
revoke all on function public.vtu_reserve_order(text,text,text,text,bigint,text,text,text) from public, anon;
grant execute on function public.vtu_reserve_order(text,text,text,text,bigint,text,text,text) to authenticated;

create or replace function public.vtu_finalize_order(
  p_order_id uuid,
  p_status text,
  p_provider_order_id text,
  p_provider_status text,
  p_remark text,
  p_response jsonb
)
returns void
language plpgsql
security definer
set search_path = public
as $$
declare
  v_order public.vtu_orders;
begin
  if auth.role() <> 'service_role'
     and not public.has_role(array['super_admin']::public.app_role[]) then
    raise exception 'Not authorized';
  end if;

  select * into v_order from public.vtu_orders where id = p_order_id for update;
  if not found then raise exception 'VTU order not found'; end if;
  if v_order.status in ('successful','failed','refunded') then return; end if;
  if p_status not in ('pending','successful','failed') then raise exception 'Invalid provider status'; end if;

  if p_status = 'failed' then
    perform public.credit_wallet(
      v_order.user_id, 'cash', v_order.amount_kobo,
      'vtu_refund', 'vtu', v_order.id,
      'vtu-refund:' || v_order.request_id,
      'Refund for failed airtime/data purchase', null
    );
    update public.vtu_orders
    set status = 'refunded',
        provider_order_id = coalesce(p_provider_order_id, provider_order_id),
        provider_status = p_provider_status,
        provider_remark = p_remark,
        provider_response = p_response,
        updated_at = now(),
        completed_at = now()
    where id = p_order_id;
  else
    update public.vtu_orders
    set status = p_status,
        provider_order_id = coalesce(p_provider_order_id, provider_order_id),
        provider_status = p_provider_status,
        provider_remark = p_remark,
        provider_response = p_response,
        updated_at = now(),
        completed_at = case when p_status = 'successful' then now() else null end
    where id = p_order_id;
  end if;
end;
$$;
revoke all on function public.vtu_finalize_order(uuid,text,text,text,text,jsonb) from public, authenticated;
grant execute on function public.vtu_finalize_order(uuid,text,text,text,text,jsonb) to service_role;

commit;
