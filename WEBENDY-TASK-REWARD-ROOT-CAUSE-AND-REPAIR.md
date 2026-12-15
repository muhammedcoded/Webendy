# Webendy task reward and TikTok external-open repair (2026-12-15)

## Root cause findings from source inspection
1. `platform_tasks.proof_required` was created with a database default of TRUE. The task uploader UI defaulted to false, but older tasks and deployments that had not applied the automatic-reward migration could remain flagged for manual review. This can keep tasks in progress or route them away from automatic credit.
2. The task completion frontend depends on the database migrations being applied. Merely deploying the Next.js source does not update Supabase RPC behaviour.
3. Wallet and ledger query errors in `loadAccountData` were silently ignored, which could leave the dashboard showing a zero wallet without surfacing a read failure.
4. TikTok's embedded player was not reliably loading for this user. The current task UI now uses an external TikTok URL instead of depending on the embedded player.

## Changes in this update
- TikTok task now opens the supplied TikTok URL in a new tab. On supported mobile devices, the OS/browser may route the link to the TikTok app; otherwise it opens in the browser.
- The 30-second countdown starts only after the link successfully opens.
- The completion button remains visible and unlocks after 30 seconds (or a longer configured duration).
- Clicking completion invokes the same platform completion RPC and reward confirmation flow.
- Website Visit remains 10 seconds, with an explicit completion button.
- Wallet, wallet-ledger and platform-assignment query errors are now surfaced instead of being silently treated as zero/empty data.
- New SQL migration changes `proof_required` default to FALSE and backfills it from the creator's explicit `task_config.manual_review` setting.
- New SQL migration replaces `complete_platform_task` so Website Visit requires 10 seconds and external TikTok tasks require at least 30 seconds. It validates assignment ownership/status, creator manual-review choice, available task quantity, assignment duration, and exact stored reward.
- Completion credits the Task Wallet through `credit_wallet`, writes the earnings record, updates the assignment and task count, and returns the ledger ID. The existing per-assignment idempotency key prevents double payment.

## New required migration
`20261215000300_task_rewards_auto_default_and_external_tiktok.sql`

Apply it after the existing migrations in timestamp order. It must be applied to Supabase, not merely included in the ZIP.

## Important TikTok limitation
Because TikTok is opened outside Webendy, the 30-second gate measures elapsed time after the link opens. It cannot verify that the video actually played or that the user watched it. This is an intentional reliability tradeoff to avoid the broken iframe dependency. Do not describe it as verified playback.

## Verification
- TypeScript/TSX syntax transpilation passed for 103 source files with zero syntax diagnostics.
- ZIP integrity passed.
- Full production build, live Supabase SQL execution, actual wallet credit, and TikTok app deep-link behaviour have not been verified in a live environment.
- This migration has not been applied to the user's Supabase project, and this package has not been deployed to Railway.
