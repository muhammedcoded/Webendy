# Webendy TikTok playback and task reward audit (2026-12-15)

## TikTok implementation changes
- Replaced the old click-to-start elapsed timer with the official TikTok Embed Player event interface.
- The iframe has a stable ID and the browser accepts player messages only from `https://www.tiktok.com` and from that exact iframe window.
- `onStateChange` is used to track playing, paused, buffering and ended states.
- `onCurrentTime` contributes progress only while the player reports active playback and the position moves forward within reasonable timing bounds.
- Seeking, pauses, buffering and implausible jumps do not add client-side progress.
- The user-facing completion button stays visible and unlocks at the configured duration, with a 30-second minimum.
- The completion click first flushes the latest playback progress to Supabase, then invokes the completion RPC.
- TikTok errors stop playback tracking and show an error rather than granting a reward.

## Server-side reward protections
- Added migration `20261215000200_tiktok_playback_progress_and_reward_validation.sql`.
- Added server-side playback position, heartbeat timestamp and playback-state fields to `platform_task_assignments`.
- Added `record_platform_task_playback_progress`, restricted to the authenticated owner of a TikTok assignment.
- Server progress increments only when successive heartbeat time and video position deltas are plausible.
- The completion RPC uses the database-recorded `watched_seconds` for TikTok tasks, not the client-supplied watched counter.
- TikTok completion requires at least 30 seconds server-recorded progress (or a longer creator-configured duration).
- The existing idempotency key `platform-task-reward:<assignment-id>` is retained for wallet credit.
- The completion transaction credits the task wallet using the assignment's stored `reward_kobo`, inserts the earnings record and updates task completion count.
- The frontend checks that the assignment is approved and the returned wallet ledger entry exists before displaying success.

## Reward flow review
- Platform auto-credit path: `complete_platform_task` -> `credit_wallet` -> `wallet_ledger` -> `earnings`.
- `credit_wallet` locks the wallet and uses a unique idempotency key, preventing repeat credits for the same assignment.
- Manual-review platform tasks use `submit_platform_task_proof` and are paid by `review_platform_task` only after approval.
- Campaign tasks use their separate campaign assignment and approval functions. This update does not rewrite those existing campaign workflows.
- The dashboard refreshes account data after completion and only displays the success state after verifying the ledger entry.

## Verification completed
- ZIP integrity passed.
- TypeScript/TSX syntax transpilation passed for all 103 TypeScript/TSX source files with zero syntax diagnostics.
- Static assertions passed for iframe identity, TikTok origin/source validation, playback-state tracking, removal of the click-only timer, database progress RPC, server duration enforcement and idempotent wallet key.

## Not verified
- Full `npm run typecheck` and Next.js production build were not run because the extracted project has no installed `node_modules`.
- SQL was inspected but not executed against a PostgreSQL/Supabase database in this environment.
- Real TikTok iframe playback and wallet credit have not been tested in a live browser/staging account.
- TikTok player availability remains subject to TikTok embed permissions, regional availability, cookies and browser restrictions. Playback events improve evidence but cannot prove human attention or make client-originated activity impossible to spoof.

## Deployment instruction
Apply migrations in timestamp order, including the new `20261215000200_tiktok_playback_progress_and_reward_validation.sql`, to a staging Supabase project first. Test with a small reward, verify exactly one task-wallet ledger credit, then test duplicate clicks and retries before production.
