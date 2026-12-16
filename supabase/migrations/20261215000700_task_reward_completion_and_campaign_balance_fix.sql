-- Webendy task reward completion hardening.
-- Fixes campaign earnings rows that were credited to the wallet but had no
-- withdrawable remaining_amount_kobo, and aligns campaign duration with the
-- task catalog's configured requirements.
begin;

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
  v_unit_price bigint;
  v_allocated bigint := 0;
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

  -- Explicit advertiser/task configuration takes precedence over legacy defaults.
  v_required := greatest(0, coalesce(
    nullif(v_catalog.requirements->>'wait_seconds', '')::integer,
    nullif(v_catalog.requirements->>'minimum_watch_seconds', '')::integer,
    case
      when lower(v_catalog.task_type) like '%website%'
        or lower(v_catalog.task_type) like '%blog_view%'
        or lower(v_catalog.task_type) like '%landing_page%' then 10
      when lower(v_catalog.task_type) like '%tiktok%' then 30
      when lower(v_catalog.task_type) like '%youtube%' or lower(v_catalog.task_type) like '%watch_hour%' then 20
      when lower(v_catalog.task_type) like '%spotify%' then 20
      else 0
    end
  ));

  if v_watched < v_required
     or extract(epoch from (now() - v_assignment.created_at)) < v_required then
    raise exception 'Please complete the required task duration before claiming your reward. Required: % seconds; recorded: % seconds.', v_required, v_watched;
  end if;
  if v_assignment.reward_kobo <= 0 then raise exception 'This task has no configured reward.'; end if;
  if v_campaign_task.approved_quantity >= v_campaign_task.required_quantity then
    raise exception 'This campaign task has reached its completion limit.';
  end if;

  select advertiser_unit_price_kobo into v_unit_price
  from public.campaign_tasks where id = v_campaign_task.id;

  v_ledger := public.credit_wallet(
    v_assignment.tasker_id, 'task', v_assignment.reward_kobo,
    'task_reward', 'campaign_task', p_assignment_id,
    'task-reward:' || p_assignment_id::text,
    'Completed advertiser campaign task reward', auth.uid()
  );

  insert into public.earnings(
    user_id, wallet_type, source_type, source_id, amount_kobo,
    remaining_amount_kobo, status, approved_by, approved_at, ledger_id
  ) values (
    v_assignment.tasker_id, 'task', 'task', p_assignment_id,
    v_assignment.reward_kobo, v_assignment.reward_kobo,
    'available', null, now(), v_ledger
  )
  on conflict(source_type, source_id, user_id) do update
    set ledger_id = coalesce(earnings.ledger_id, excluded.ledger_id),
        approved_at = coalesce(earnings.approved_at, excluded.approved_at);

  -- Reconcile the withdrawable amount without restoring funds already reserved or paid.
  select coalesce(sum(a.amount_kobo), 0) into v_allocated
  from public.withdrawal_earning_allocations a
  where a.earning_id = (
    select e.id from public.earnings e
    where e.source_type = 'task' and e.source_id = p_assignment_id
      and e.user_id = v_assignment.tasker_id
  ) and a.status in ('pending','paid');

  update public.earnings
  set remaining_amount_kobo = greatest(0, amount_kobo - v_allocated),
      status = case
        when amount_kobo - v_allocated > 0 then 'available'
        when exists (
          select 1 from public.withdrawal_earning_allocations a
          where a.earning_id = public.earnings.id and a.status = 'pending'
        ) then 'processing'
        when exists (
          select 1 from public.withdrawal_earning_allocations a
          where a.earning_id = public.earnings.id and a.status = 'paid'
        ) then 'paid'
        else 'available'
      end
  where source_type = 'task' and source_id = p_assignment_id
    and user_id = v_assignment.tasker_id;

  update public.task_assignments
  set status = 'approved', reviewed_at = now(),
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

  insert into public.campaign_daily_metrics(campaign_id, metric_date, approved_actions, advertiser_spend_kobo)
  values(v_campaign.id, current_date, 1, coalesce(v_unit_price, 0))
  on conflict(campaign_id, metric_date) do update
    set approved_actions = public.campaign_daily_metrics.approved_actions + 1,
        advertiser_spend_kobo = public.campaign_daily_metrics.advertiser_spend_kobo + excluded.advertiser_spend_kobo;

  return v_ledger;
end;
$$;

revoke all on function public.complete_campaign_task(uuid, integer) from public, anon;
grant execute on function public.complete_campaign_task(uuid, integer) to authenticated;

commit;
