# Webendy task completion source review and follow-up patch
Date: 15 December 2026

## Files reviewed
- `components/customer/DashboardPage.tsx`
- `supabase/migrations/20261215000400_unified_platform_campaign_task_rewards.sql`
- `supabase/migrations/20261215000500_task_completion_and_cash_wallet_consistency.sql`
- `WEBENDY-TASK-COMPLETION-FOLLOWUP-FIX-2026-12-15.md`
- `WEBENDY-END-TO-END-EARNINGS-REPAIR-2026-12-15.md`

## Findings
1. The customer completion handler calls `complete_platform_task` for platform assignments and `complete_campaign_task` for advertiser campaign assignments. It checks the RPC error and requires a returned ledger UUID before showing automatic-credit success.
2. The SQL completion functions are intended to perform the wallet ledger credit, earnings insert and assignment approval in one database transaction. The platform function also uses persisted playback progress.
3. The UI correctly keeps manual-review submissions in review rather than claiming they were paid.
4. A wallet refresh weakness was found: `loadAccountData()` treated a failure reading `wallet_ledger` as a fatal error before setting wallet balances. This could leave the Task Wallet display stale even if the completion RPC had committed successfully.
5. The source ZIP contains migration `20261215000500_task_completion_and_cash_wallet_consistency.sql`, but source files alone do not prove that migration has been applied to the live Supabase project or that the matching source has been deployed to Railway.

## Follow-up patch
`DashboardPage.tsx` now sets Task and Affiliate wallet balances immediately after the wallets query succeeds. A transaction-history read error is logged separately and no longer blocks wallet balance refresh. Task and transaction history loading continues when its own query succeeds.

## Validation
- ZIP extracted successfully.
- `DashboardPage.tsx` TypeScript/TSX transpilation: zero syntax diagnostics.
- Full `npm run typecheck` could not be completed: this archive does not include `node_modules`, and the checked-out `tsconfig.tsbuildinfo` refers to a different historical `src/webendy-repair` tree that is not present in this ZIP.
- Next.js production build not run.
- SQL migration was reviewed as source but not executed against the live Supabase database.
- No live Supabase RPC, wallet balance, VTU provider or Railway deployment test was possible here.

## Required live checks
1. Confirm migration version `20261215000500` exists in `supabase_migrations.schema_migrations` for the same Supabase project used by the deployed app. Apply the migration only if it is not already recorded as applied.
2. Deploy this source to the Railway environment connected to that same Supabase project.
3. Complete one eligible platform task and one eligible advertiser campaign task. Confirm each assignment becomes `approved`, exactly one Task Wallet ledger credit exists, exactly one available task earning exists, and the UI displays the updated balance and Completed status after refresh.
4. Test a manual-review task separately. It must remain under review and must not credit until staff approval.
5. Test airtime and data purchases. They must appear as cash-wallet transactions and must not change Task or Affiliate wallet balances.

Do not treat static source review as proof of live payment correctness.
