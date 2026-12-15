# Webendy release package check

Date: 15 December 2026

## Included source
This package is based on the Webendy end-to-end task earnings and VTU repair source bundle. It includes the task completion and wallet activity frontend updates, the unified task reward migrations, and the corrected `20261215000500_task_completion_and_cash_wallet_consistency.sql` migration.

## Corrections included in the migration
- Correct PostgreSQL `RAISE EXCEPTION` formatting with `%` placeholders and `USING` arguments.
- Drops only the exact existing `public.review_platform_task(uuid, boolean, text)` signature before recreating it, because PostgreSQL cannot replace a function with a different return type.
- Restores execute grants after recreating the function.

## Checks performed
- ZIP integrity of the source archives: passed.
- TypeScript/TSX syntax transpilation: 103 files, zero syntax diagnostics.
- Confirmed corrected migration is included at the Supabase migration path.
- Confirmed no duplicate migration version names in `supabase/migrations`.

## Checks not completed
- Full TypeScript typecheck: blocked because dependency installation did not complete and the local environment lacks the React and Node type packages.
- Next.js production build: not run because dependency installation timed out.
- Live Supabase migration execution and Railway deployment: not performed from this environment.

## Deployment notes
- Keep a database backup before applying any migrations.
- The `20261215000500` migration is the one that was reported successful in Supabase during this conversation. Do not manually run it again if it is already recorded as applied by your migration workflow.
- Deploy this source to a staging environment first, then run the YouTube, Spotify, campaign, wallet, and VTU acceptance tests. Do not treat static syntax validation as proof that production is fully fixed.
