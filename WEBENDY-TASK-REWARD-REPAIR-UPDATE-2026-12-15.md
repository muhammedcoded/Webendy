# Webendy task and reward repair update
Date: 15 December 2026

## Scope
Reviewed the supplied Webendy source archive, including Tasker dashboard task loading and execution, advertiser campaign task setup, platform task setup, task completion RPCs, wallet ledger and earnings tables, and the supplied Supabase migration sequence. This is a source review and patch, not a live production database inspection or deployment.

## Defects confirmed and corrected in this source

1. **Media players were tied to the entire task-list array.** The Tasker dashboard refreshes its account data every 20 seconds and replaces the task array. The Spotify and YouTube player effects depended on that array, so a normal dashboard refresh destroyed and recreated the embedded player, reset playback progress and could remove the Spotify completion control. Their lifecycle now depends on the active task modal instead, so background data refreshes do not tear down an in-progress player.
2. **YouTube stopped itself at the completion threshold.** The previous playback poll paused the video and auto-submitted immediately when the required duration was reached. If the RPC failed, the tasker was left with a paused player and no useful completion action. YouTube now continues playing, displays a persistent completion button, and enables it only after the required active playback duration has accumulated. The tasker explicitly clicks “I have watched this video” to submit.
3. **Campaign task history lost its destination URL after reload.** The Tasker campaign-assignment query did not select `campaign_tasks.destination_url`, and the assignment mapping did not retain it. A task could open correctly immediately after acceptance but lose its video/music/website destination after a dashboard reload. The query and mapping now retain the URL.
4. **Campaign media duration mapping was incomplete.** Campaign website, blog and landing-page task types now use the same 10-second client-side minimum mapping used by the database completion function.
5. **Supabase migration version collision.** Two SQL files shared migration version `20261214000200`. Supabase migration versions must be unique. The service gallery migration was renamed to `20261214000250_service_listing_multiple_images.sql`, and the source documentation reference was updated. The migration is idempotent (`ADD COLUMN IF NOT EXISTS`) and remains ordered before `20261215000100`.

## Reward and database flow reviewed

- Platform tasks: `claim_platform_task` creates `platform_task_assignments`; automatic completion uses `complete_platform_task`; proof/manual-review tasks use `submit_platform_task_proof` and staff review.
- Advertiser campaign tasks: `accept_campaign_task` creates `task_assignments`; automatic completion uses `complete_campaign_task`; manual-review campaigns use `submit_task_proof` and staff review.
- Both automatic completion functions lock the assignment, validate ownership and status, check the task/campaign and reward conditions, call `credit_wallet` for the `task` wallet, write an `earnings` row with the ledger ID, and use assignment-specific idempotency keys.
- Affiliate earnings remain separate from Task Wallet earnings.
- The latest unified migration also reconciles already-approved assignments and enforces the three-task-per-Lagos-day limit across platform and campaign assignments.

## Important production dependency

The source archive includes `supabase/migrations/20261215000400_unified_platform_campaign_task_rewards.sql`. The application cannot use the new campaign completion RPC or the final unified database logic until this migration and all earlier migrations have been applied to the correct Supabase project in order. Including a migration file in Git or deploying Next.js does not apply it to Supabase.

Before deploying, inspect the remote migration history. In particular, the former duplicate `20261214000200` version may already have been applied manually or by an earlier deployment. The renamed `20261214000250` service gallery migration is safe to run again because its schema change uses `IF NOT EXISTS`, but the remote migration history should still be checked.

## Validation performed

- ZIP extraction and source inspection completed.
- TypeScript/TSX syntax transpilation: 103 files checked, zero syntax diagnostics.
- Migration filename scan: zero duplicate migration versions after the rename.
- Full `npm run typecheck`: blocked because this extracted package does not have its Next.js, React, Supabase and Node type dependencies installed. The reported missing modules/types are environment/dependency errors; a full typecheck has not passed.
- Next.js production build: not completed.
- SQL execution, Supabase RLS/RPC behaviour, actual wallet credit, Spotify/YouTube provider playback, and Railway deployment: not verified live. No Supabase or Railway connection was available in this session.

## Required live acceptance tests

1. Apply the complete migration sequence to staging and confirm migration history has no duplicate versions or failed migrations.
2. Create a platform YouTube task, claim it, play it beyond the configured duration, click the completion button, and verify the modal changes to success and exactly one Task Wallet ledger credit and one available earnings row exist.
3. Repeat with a Spotify track. Keep the Tasker dashboard open through a background refresh and confirm playback and the completion button remain intact.
4. Repeat both tests after closing and reopening the task page to verify assignment destination URLs and progress setup survive reloads.
5. Create an advertiser YouTube/Spotify campaign with manual review off and verify automatic reward credit. Repeat with manual review on and verify it remains pending until approval.
6. Check wallet balance against the wallet ledger and verify no duplicate credit after retrying a completion request.
7. Test the three-task daily limit across both platform and campaign tasks.

## Deployment caution

Do not claim production is fixed until the matching source is deployed to Railway, the migration is applied to the intended Supabase project, and the acceptance tests above pass with a real Tasker test account. Never paste Supabase service-role keys, database passwords, Paystack secrets or Railway tokens into chat.
