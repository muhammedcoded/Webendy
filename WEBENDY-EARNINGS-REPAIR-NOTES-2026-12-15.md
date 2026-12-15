# Webendy task earnings repair

## Changes in this package

1. Adds migration `20261215000600_final_task_earnings_accounting_repair.sql` after the existing `20261215000500` migration. It redefines platform and campaign completion, writes the Task Wallet ledger credit and earnings row in the same transaction, initializes `remaining_amount_kobo`, restores campaign approved-action/spend metrics, preserves the five-task daily limit, and repairs eligible legacy task/affiliate earnings balances using withdrawal allocations.
2. Updates the platform website-visit completion duration to use `task_config.wait_seconds`, then `minimum_watch_seconds`, with a 10-second fallback.
3. Removes the duplicate TikTok modal effect that reset the shared watch counter after saved progress had been hydrated.
4. Preserves the existing separate Task, Affiliate and Cash wallets.

## Important deployment steps

- Apply this migration to the correct Supabase project after all migrations through `20261215000500`. Do not rerun old migrations manually.
- Deploy the matching source to Railway.
- Run `supabase/verification/task_wallet_integrity_checks.sql` and the included post-repair verification SQL.
- The nine assignments previously reported with `in_progress` and `watched_seconds = 0` are not automatically paid. They must be completed through the corrected flow. Do not manually credit them without verified completion.

## Verification limits

This package has not been executed against the live Supabase database and has not been deployed to Railway. A full Next.js build was not run because dependencies are not installed in this environment. Do not treat the live system as repaired until the migration succeeds and the acceptance checks pass.
