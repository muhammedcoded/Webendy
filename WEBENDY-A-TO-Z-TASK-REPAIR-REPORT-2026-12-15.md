# Webendy task and earnings repair report

## Source reviewed
- Uploaded project ZIP: `Webendy-task-earnings-repair-typescript-fix-2026-12-15.zip`
- 217 project files extracted, including 60 original Supabase migrations.
- Added migration: `20261215000700_task_reward_completion_and_campaign_balance_fix.sql`.

## Changes made
1. Replaced the four visible task tabs with only `Available` and `Completed`.
2. Accepted assignments remain in Available so taskers can continue them. Review-pending and rejected assignments remain visible there with an appropriate label.
3. Removed the reset of task watch time when reopening an accepted task.
4. Changed task completion UI to trust the completion RPC's transaction result instead of blocking success on three follow-up table reads. The completion RPC must return its ledger UUID for auto-credited tasks.
5. Prevented duplicate concurrent completion clicks for the same assignment.
6. Updated the displayed Task Wallet optimistically after a successful completion RPC, then refreshes account data.
7. Saves the latest platform watch seconds when a task modal is closed.
8. Campaign task duration now reads `task_catalog.requirements.wait_seconds` or `minimum_watch_seconds` before legacy defaults.
9. Added a migration to repair campaign reward `remaining_amount_kobo` after credit, accounting for pending and paid withdrawal allocations, and to align campaign duration validation with task configuration.
10. Relaxed YouTube playback polling so valid playback progress is not discarded merely because the iframe reports a larger time delta between polls. Spotify playback deltas now allow up to five seconds per update.

## Checks performed
- All 103 TypeScript/TSX files passed TypeScript transpile syntax diagnostics.
- All 61 SQL migration filenames have unique numeric versions.
- Static checks confirm only two visible task tabs remain and the old In Progress summary/tab markup is gone.
- ZIP integrity checked after packaging.

## Not verified
- `npm run typecheck` could not complete because dependency installation timed out and the available local `node_modules` copy was incomplete (missing React and Node type definitions).
- A full Next.js production build was not completed.
- No live Supabase credentials or database connection were available, so migration execution, RLS behavior, RPC execution, wallet balance changes, and real task payouts have not been verified against the live database.
- Browser playback and completion tests for YouTube, Spotify, TikTok and external websites were not performed.

## Deployment order
1. Back up the Supabase database.
2. Apply `20261215000700_task_reward_completion_and_campaign_balance_fix.sql` after the existing `20261215000600` migration.
3. Deploy the updated application.
4. Run the included verification SQL and test one task per task type using a test account before enabling production task rewards.

Do not manually credit old assignments solely because they are stuck in `in_progress`. Confirm their actual completion and existing wallet/earnings/ledger records first.
