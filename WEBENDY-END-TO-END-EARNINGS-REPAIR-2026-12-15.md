# Webendy end-to-end task earnings and VTU repair
Date: 15 December 2026

## What this update addresses

This update continues from the supplied Webendy source and the unified task-reward repair. It focuses on the points that were still causing real-user failures or confusing financial history:

1. Persist platform-task playback progress in `platform_task_assignments.watched_seconds`, so a dashboard refresh or reopening a task does not throw away already-counted YouTube/Spotify playback time.
2. Complete a platform task using the greater of the submitted playback time and the server-persisted playback time.
3. Fix a critical earnings-accounting defect: several task completion functions omitted `earnings.remaining_amount_kobo`. That column defaults to zero, but the withdrawal allocator reads it to determine withdrawable earnings. New task completions and staff approvals now initialize it to the reward amount. Existing zero-remaining task/affiliate earnings are safely reconstructed from pending and paid withdrawal allocations, without restoring amounts already paid or reserved.
4. Ensure advertiser campaign auto-completion also updates campaign approved-action and spend metrics, not just the Task Wallet.
5. Keep the Spotify completion action visible throughout the task. It becomes enabled only after the configured listening duration. Reaching the duration no longer automatically pauses a direct audio player or submits the task.
6. Immediately move the task card into the Completed tab after the completion RPC succeeds, while refreshing the account data in the background.
7. Show wallet activity from Task, Affiliate and Cash wallets in the member's Recent Transactions table, with the wallet clearly identified. Do not hide airtime/data purchases, refunds or wallet funding from financial activity.
8. Reassert that airtime and data purchases debit the separate `cash` wallet, and failed provider orders refund that same wallet through idempotent wallet functions. VTU purchases are expenses/transactions, not task earnings, and are not mixed into the Task Wallet or Affiliate Wallet balances.
9. Restore the agreed maximum of five accepted tasks per Tasker per Lagos calendar day across platform and campaign assignments. This supersedes the three-task trigger in the previous draft migration and preserves the product rule previously supplied for Webendy.

## Source of truth and accounting

- Task rewards: `earnings` + `wallet_ledger` + `wallets.wallet_type = 'task'`.
- Affiliate rewards: separate `earnings` rows and `wallets.wallet_type = 'affiliate'`.
- Airtime/data purchases: `vtu_orders` + `wallet_ledger` + `wallets.wallet_type = 'cash'`.
- Failed airtime/data purchases: a cash-wallet `vtu_refund` ledger credit, idempotent by provider request reference.
- Wallet balances remain independent. The Recent Transactions display is a combined activity feed only; it does not combine balances or withdrawal eligibility.

## New migration

`supabase/migrations/20261215000500_task_completion_and_cash_wallet_consistency.sql`

Apply this after `20261215000400_unified_platform_campaign_task_rewards.sql` and all earlier migrations. It redefines the platform completion function, adds `record_platform_task_progress`, restores the five-task daily cap, and reasserts the cash-wallet VTU reserve/refund functions.

## Frontend changes

- `components/customer/DashboardPage.tsx`
  - Includes all wallet-ledger activity in Recent Transactions and labels the source wallet.
  - Persists platform media progress every five seconds.
  - Hydrates saved platform playback progress when a task is reopened.
  - Keeps Spotify's completion action visible and does not auto-stop direct audio playback at the threshold.
  - Marks the completed task locally as Completed as soon as the completion RPC succeeds.

## Existing in-progress tasks

Existing `in_progress` assignments are not automatically credited by this migration. A user must complete the task through the completion flow. This avoids paying tasks for which the database has no reliable completion evidence. Once the migration is active, platform playback progress is saved and a successful completion atomically records the assignment approval, earnings row and Task Wallet ledger credit. The completion function is idempotent and cannot pay the same assignment twice.

## Verification performed on this package

- ZIP extracted successfully.
- TypeScript/TSX syntax transpilation: 103 files, zero syntax diagnostics after the changes.
- Confirmed the frontend no longer filters `vtu_purchase`, `vtu_refund` or cash-wallet activity out of the Recent Transactions view.
- Confirmed the Spotify completion button is not conditional on a playback-start event and direct audio playback is not automatically paused at the reward threshold.
- Confirmed the migration initializes `remaining_amount_kobo` for new task earnings and repairs eligible legacy rows using withdrawal allocations.
- Confirmed campaign auto-completion updates approved-action and advertiser-spend metrics.
- Confirmed the migration uses the existing `credit_wallet` and `debit_wallet` idempotency mechanisms for VTU transactions.
- `npm ci --offline` could not complete because the local npm cache does not contain the `xlsx@0.18.5` package. Therefore a full dependency-backed TypeScript typecheck and Next.js production build were not run.
- SQL was statically reviewed but not executed against the live Supabase database.
- The migration has not been applied to Supabase, and this source has not been deployed to Railway.

## Required live acceptance tests

1. Apply the migrations to the intended Supabase project and verify no migration failures.
2. Accept a platform YouTube task, watch the configured duration, refresh the dashboard, reopen the assignment, and confirm saved seconds remain.
3. Complete the YouTube task. Confirm the assignment is `approved`, exactly one available task earning exists, exactly one Task Wallet ledger credit exists, the Task Wallet increases by the reward, and the card appears in Completed with a task-done date.
4. Repeat with Spotify. Confirm the player remains mounted during the dashboard's background refresh, the completion button remains visible, playback is not forcibly stopped at the threshold, and the reward credits once.
5. Repeat with an advertiser campaign task with manual review off. Confirm automatic credit. Repeat with manual review on and confirm no credit occurs until staff approval.
6. Make an airtime purchase and a data purchase. Confirm both debit the cash wallet, appear in `vtu_orders` and Recent Transactions, and do not change task or affiliate balances.
7. Simulate a failed VTU provider response. Confirm the cash wallet receives exactly one refund and the order shows `refunded`.
8. Compare every wallet balance with its ledger net balance.
9. Confirm no more than five assignments can be accepted across both task types per Lagos day.
10. Confirm affiliate earnings and withdrawals remain separate from task earnings.

## Deployment caution

Do not claim production is fixed until the migration has been applied to the correct Supabase project, the matching source has been deployed to Railway, and the live acceptance tests pass. Do not paste Supabase service-role keys, database passwords, Paystack secrets or Railway tokens into chat.
