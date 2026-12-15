-- Read-only verification queries for the Webendy task reward and VTU repair.
-- Replace the UUID below with the Tasker user ID being checked.

-- 1. All platform and campaign assignments, normalized to text status.
select
  'platform'::text as assignment_source,
  a.id as assignment_id,
  a.tasker_id,
  a.reward_kobo,
  a.status::text as status,
  a.watched_seconds,
  a.created_at,
  a.reviewed_at
from public.platform_task_assignments a
where a.tasker_id = '2ed2dc87-353f-43f3-b8ac-74592f1c78c9'::uuid
union all
select
  'campaign'::text as assignment_source,
  a.id as assignment_id,
  a.tasker_id,
  a.reward_kobo,
  a.status::text as status,
  null::integer as watched_seconds,
  a.created_at,
  a.reviewed_at
from public.task_assignments a
where a.tasker_id = '2ed2dc87-353f-43f3-b8ac-74592f1c78c9'::uuid
order by created_at desc;

-- 2. Task earnings, their wallet ledger credits and assignment status.
select
  e.id as earning_id,
  e.source_id as assignment_id,
  e.amount_kobo,
  e.status as earning_status,
  e.ledger_id,
  l.wallet_type,
  l.direction,
  l.transaction_type,
  l.amount_kobo as ledger_amount_kobo,
  l.idempotency_key,
  e.created_at
from public.earnings e
left join public.wallet_ledger l on l.id = e.ledger_id
where e.user_id = '2ed2dc87-353f-43f3-b8ac-74592f1c78c9'::uuid
  and e.source_type = 'task'
order by e.created_at desc;

-- 3. Compare each wallet balance with the signed ledger total.
with ledger_totals as (
  select
    wallet_id,
    sum(case when direction = 'credit' then amount_kobo else -amount_kobo end) as ledger_balance_kobo
  from public.wallet_ledger
  where user_id = '2ed2dc87-353f-43f3-b8ac-74592f1c78c9'::uuid
  group by wallet_id
)
select
  w.wallet_type,
  w.balance_kobo,
  coalesce(t.ledger_balance_kobo, 0) as ledger_balance_kobo,
  w.balance_kobo - coalesce(t.ledger_balance_kobo, 0) as difference_kobo
from public.wallets w
left join ledger_totals t on t.wallet_id = w.id
where w.user_id = '2ed2dc87-353f-43f3-b8ac-74592f1c78c9'::uuid
order by w.wallet_type;

-- 4. Airtime/data orders and their cash-wallet debit/refund ledger entries.
select
  o.id as order_id,
  o.service_type,
  o.network_name,
  o.recipient_phone,
  o.amount_kobo,
  o.status as order_status,
  o.provider_status,
  o.request_id,
  l.wallet_type,
  l.direction,
  l.transaction_type,
  l.amount_kobo as ledger_amount_kobo,
  l.idempotency_key,
  o.created_at
from public.vtu_orders o
left join public.wallet_ledger l
  on l.reference_id = o.id
  or l.idempotency_key in ('vtu-reserve:' || o.request_id, 'vtu-refund:' || o.request_id)
where o.user_id = '2ed2dc87-353f-43f3-b8ac-74592f1c78c9'::uuid
order by o.created_at desc;

-- 5. Actual withdrawal requests for the Tasker. Do not infer a withdrawal
-- from a wallet-ledger reference until the matching request row is found.
select
  id,
  wallet_type,
  amount_kobo,
  task_amount_kobo,
  affiliate_amount_kobo,
  status::text as status,
  failure_reason,
  payout_reference,
  transfer_reference,
  requested_at,
  processed_at
from public.withdrawal_requests
where user_id = '2ed2dc87-353f-43f3-b8ac-74592f1c78c9'::uuid
order by requested_at desc
limit 30;
