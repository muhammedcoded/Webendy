# Webendy unified task reward repair
Date: 15 December 2026

## Source inspected
This update is based on the complete `webendy-repair` source project extracted from the latest supplied task-reward ZIP. The project contained 207 archive entries and 103 TypeScript/TSX source files.

## Root causes found
1. Platform tasks and advertiser campaign tasks used different completion paths. The platform path called `complete_platform_task`, which credited the Task Wallet. Advertiser campaign tasks always called `submit_task_proof`, which only changed the assignment to submitted and waited for staff approval. Consequently, campaign tasks could not auto-credit even when the advertiser did not intend manual review.
2. The campaign task schema had no `manual_review` field, and the advertiser campaign creation form had no manual-review selection. The tasker UI therefore could not know whether campaign work should be auto-credited or reviewed.
3. The frontend awaited a full dashboard data refresh before switching to the success/closed popup. A read error after the database had already committed a reward could leave the popup open and make a successful reward look like a failed completion.
4. The earlier `20261215000300` migration changed `proof_required` using `task_config.manual_review`, conflating evidence upload requirements with the separate manual-review choice. The new migration preserves existing proof flags, restores the false default for new tasks, and re-infers known upload/recording task types. Arbitrary evidence flags overwritten by the earlier migration cannot be reconstructed if that migration has already been applied.
5. The platform claim RPC still had a five-task daily check, while the current product rule is three tasks per Lagos day. A database trigger now enforces the three-task limit across both assignment tables, including concurrent claims.
6. Campaign task cards did not pass the destination URL and task type into the accepted assignment modal, which could prevent website/video/music tasks from opening their destination/player.

## Changes made
- Added `campaign_tasks.manual_review`, default false.
- Added an advertiser-side checkbox, off by default, to request manual review. The choice is saved with campaign tasks.
- Added `complete_campaign_task`, which checks assignment ownership/status, task and campaign availability, configured reward, required duration for common media/website task types, and quantity limits. It credits the Task Wallet, inserts the earnings row, approves the assignment and increments the campaign approved quantity in one database transaction.
- Updated platform task completion to keep `proof_required` and `task_config.manual_review` separate, validate the accepted assignment reward, and use idempotent wallet credit.
- Kept manual-review campaign submissions on the existing `submit_task_proof` and admin approval workflow.
- Updated the tasker completion flow to call the correct completion path for platform vs advertiser campaign tasks.
- Added campaign task type, destination URL and manual-review mode to the accepted task modal data.
- Enabled existing YouTube, TikTok and Spotify player/task flows to identify campaign media tasks as well as platform tasks.
- Kept TikTok on the external-link approach with an elapsed-time gate. It does not verify actual viewing.
- Changed the success flow so that once the completion RPC returns its wallet ledger reference and the assignment is confirmed, the success popup closes immediately. Dashboard refresh happens in the background and cannot block the success UI.
- Added a one-time, idempotent reconciliation pass for already-approved platform/campaign assignments, using the same historical idempotency keys as their existing approval paths.
- Added a database trigger to enforce no more than three new accepted tasks per tasker per Lagos calendar day across both task systems.

## New migration
`supabase/migrations/20261215000400_unified_platform_campaign_task_rewards.sql`

Apply this migration after all previous migrations. The frontend and database migration must be deployed together.

## Checks performed
- ZIP extraction/integrity check passed.
- TypeScript/TSX transpilation syntax check passed for 103 source files with zero syntax diagnostics.
- Static implementation assertions passed for platform completion, campaign completion, manual-review selection persistence, ledger confirmation, destination URL transfer, TikTok external opening, website ten-second completion, three-task daily cap, and approved-assignment reconciliation.
- Confirmed the old campaign idempotency key `task-reward:<assignment-id>` is retained so reconciliation and auto-completion cannot pay old approved campaign assignments twice.

## Not verified
- Full TypeScript typecheck could not run because dependency installation timed out and left incomplete `node_modules`; TypeScript reported missing `@types/node`, `@types/react`, and `@types/react-dom`.
- Full Next.js production build was not completed.
- SQL was reviewed statically but not executed against a PostgreSQL/Supabase instance in this session.
- No live user account, wallet balance, task assignment, advertiser campaign or payout was available to run an end-to-end test.
- The migration has not been applied to Supabase, and this source has not been deployed to Railway.

## Required live acceptance tests after migration
1. Create an automatic ₦100 website task. Open it, wait 10 seconds, click completion. Verify one `wallet_ledger` credit, one `earnings` row, approved assignment, +₦100 Task Wallet and closed success popup.
2. Repeat the same completion request. Verify no second credit.
3. Create a TikTok task. Open its link, wait 30 seconds, click completion. Verify exact reward credit and note that this is elapsed-time, not verified video playback.
4. Create YouTube and Spotify tasks. Verify player playback progress, completion action, wallet credit and popup closure.
5. Create an advertiser campaign with manual review off. Complete it and verify immediate wallet credit.
6. Create an advertiser campaign with manual review on. Submit it and verify no wallet credit until an administrator approves it.
7. Create an evidence-upload platform task. Verify it stays pending review until approval.
8. Verify no more than three accepted tasks can be created across both task systems in one Lagos day.


## SQL enum correction (15 December 2026)
The initial migration referenced `completed` as a `submission_status` enum value. The production enum is `('in_progress','submitted','under_review','approved','rejected','cancelled')`; automatic completion is represented by `approved`, not `completed`. Corrected all campaign/platform assignment checks and the daily-limit trigger to use only valid enum labels. Campaign and platform assignments are now reconciled/recognized as approved when their wallet credit is present.


## TypeScript scope correction (15 December 2026)
Fixed TS2304 in `components/customer/DashboardPage.tsx`: `assignmentMeta` was declared inside the campaign-only `if` block and then referenced after that block. It is now declared in the surrounding function scope, assigned from the campaign assignment query, and remains null for platform tasks. This preserves campaign destination URL and manual-review metadata while removing the out-of-scope identifier.
