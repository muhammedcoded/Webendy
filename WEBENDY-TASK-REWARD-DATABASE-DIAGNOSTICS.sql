-- Run in Supabase SQL Editor against the Webendy project.
-- This is read-only. It does not alter data or expose secrets.

-- 1) Confirm the relevant migration versions recorded by Supabase.
select version
from supabase_migrations.schema_migrations
where version in (
  '20261214000200',
  '20261214000250',
  '20261214000400',
  '20261215000100',
  '20261215000200',
  '20261215000300',
  '20261215000400'
)
order by version;

-- 2) Confirm the task and wallet columns required by the current source exist.
select table_name, column_name, data_type, is_nullable
from information_schema.columns
where table_schema = 'public'
  and table_name in (
    'platform_tasks', 'platform_task_assignments',
    'campaign_tasks', 'task_assignments',
    'wallets', 'wallet_ledger', 'earnings'
  )
  and column_name in (
    'source_url', 'video_url', 'minimum_watch_seconds', 'proof_required',
    'task_config', 'manual_review', 'destination_url', 'watched_seconds',
    'reward_kobo', 'wallet_type', 'balance_kobo', 'direction',
    'amount_kobo', 'idempotency_key', 'ledger_id', 'status'
  )
order by table_name, ordinal_position;

-- 3) Confirm the final completion functions are installed.
select
  p.oid::regprocedure as function_signature,
  pg_get_functiondef(p.oid) as installed_definition
from pg_proc p
join pg_namespace n on n.oid = p.pronamespace
where n.nspname = 'public'
  and p.proname in (
    'complete_platform_task',
    'complete_campaign_task',
    'credit_wallet',
    'claim_platform_task',
    'accept_campaign_task'
  )
order by p.proname, p.oid::regprocedure::text;

-- 4) Task assignment status counts.
select 'platform' as task_source, status::text as status, count(*) as assignments
from public.platform_task_assignments
group by status::text
union all
select 'campaign' as task_source, status::text as status, count(*) as assignments
from public.task_assignments
group by status::text
order by task_source, status;

-- 5) Approved assignments that do not have a corresponding earnings row.
select 'platform' as task_source, a.id as assignment_id, a.tasker_id, a.reward_kobo, a.status
from public.platform_task_assignments a
left join public.earnings e
  on e.source_type = 'task' and e.source_id = a.id and e.user_id = a.tasker_id
where a.status = 'approved' and e.id is null
union all
select 'campaign' as task_source, a.id as assignment_id, a.tasker_id, a.reward_kobo, a.status
from public.task_assignments a
left join public.earnings e
  on e.source_type = 'task' and e.source_id = a.id and e.user_id = a.tasker_id
where a.status = 'approved' and e.id is null
order by task_source, assignment_id;

-- 6) Available task earnings whose ledger reference is missing or invalid.
select e.id as earning_id, e.user_id, e.wallet_type, e.amount_kobo, e.status, e.ledger_id
from public.earnings e
left join public.wallet_ledger l on l.id = e.ledger_id
where e.source_type = 'task'
  and e.status = 'available'
  and (e.ledger_id is null or l.id is null);

-- 7) Compare wallet balances with the net ledger movement.
-- Any rows returned need investigation before payout processing.
with ledger_totals as (
  select wallet_id,
         sum(case when direction = 'credit' then amount_kobo else -amount_kobo end) as ledger_balance_kobo
  from public.wallet_ledger
  group by wallet_id
)
select w.user_id, w.wallet_type, w.balance_kobo,
       coalesce(l.ledger_balance_kobo, 0) as ledger_balance_kobo,
       w.balance_kobo - coalesce(l.ledger_balance_kobo, 0) as difference_kobo
from public.wallets w
left join ledger_totals l on l.wallet_id = w.id
where w.balance_kobo <> coalesce(l.ledger_balance_kobo, 0)
order by w.wallet_type, w.user_id;
