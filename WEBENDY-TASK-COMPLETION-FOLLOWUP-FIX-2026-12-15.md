# Webendy task completion follow-up fix

Date: 15 December 2026

## Investigation finding

The task completion RPC already performs the assignment update, task earning insert, and Task Wallet ledger credit in one database transaction. The frontend then performed three additional read-back queries against the assignment, wallet ledger, and earnings tables before it would close the modal or move the task into Completed. Any read-back query failure, RLS visibility issue, or temporarily stale read could make the UI report failure after the database RPC had already committed. This was an unsafe success condition because the RPC's non-null ledger UUID is returned only after the database function completes successfully.

## Frontend correction

`components/customer/DashboardPage.tsx` now:

- Treats a successful completion RPC with a returned ledger UUID as the authoritative completion result. The RPC itself atomically commits the assignment status, earning, and ledger credit.
- Removes the extra client-side read-back queries that could incorrectly leave the modal open after a successful transaction.
- Immediately moves the task into Completed and opens the success state after the RPC succeeds.
- Shows the full Supabase error message, details, hint, and code when the RPC actually fails, instead of hiding the reason behind a generic message.
- Prevents duplicate completion requests for the same assignment while a request is in flight.
- Keeps manual-review submissions in the In Progress tab as Under Review and does not claim they have been credited.

## Accounting behavior retained

- Task rewards remain in the Task Wallet and are recorded in `earnings` and `wallet_ledger` by the database completion functions.
- Affiliate earnings remain separate.
- Airtime/data purchases and refunds remain cash-wallet transactions, not task earnings. The Recent Transactions view combines the activity feed and labels the wallet source without combining wallet balances.
- The existing migration `20261215000500_task_completion_and_cash_wallet_consistency.sql` is included unchanged. Do not re-run it if Supabase already records it as applied.

## Validation

- ZIP extraction and archive integrity: passed.
- TypeScript/TSX syntax transpilation: 103 files, zero syntax diagnostics.
- Full `npm run typecheck`: not completed in this environment because project dependencies and type packages are not installed. The global TypeScript invocation reports missing Next.js, React, Supabase, Node and other dependency declarations. Run `npm ci` then `npm run typecheck` in the project environment.
- Next.js production build: not run because dependencies are unavailable.
- Supabase migration execution and live task/VTU acceptance tests: not performed from this environment.

## Required live verification

1. Deploy this source to staging and ensure migration `20261215000500` is already applied to the matching Supabase project.
2. Complete a website visit task. Confirm the assignment becomes `approved`, exactly one Task Wallet ledger credit and one available earning are created, and the UI immediately moves to Completed.
3. Refresh the dashboard and confirm the task remains Completed and the Task Wallet balance matches the ledger net balance.
4. Repeat for platform, campaign, YouTube, Spotify and manual-review tasks.
5. Make a successful airtime purchase and data purchase. Confirm each appears in Recent Transactions as a cash-wallet debit, without changing Task or Affiliate wallet balances.
6. Test a failed VTU order and confirm exactly one cash-wallet refund appears.

Do not claim production is fixed until these live checks pass.
