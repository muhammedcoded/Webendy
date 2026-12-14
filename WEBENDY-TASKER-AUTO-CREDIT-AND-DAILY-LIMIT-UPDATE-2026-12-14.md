# Webendy task earning policy update, 14 December 2026

## Implemented in source
- Platform tasks default to automatic completion and reward credit. The task creator can explicitly opt into manual review using the task creation controls. Task type names such as TikTok, video, upload, or recording no longer automatically force review in the task creation and tasker UI logic.
- Added a Supabase migration that changes the platform-task completion RPC to use the creator's explicit review setting, preserves idempotent wallet crediting, and enforces a maximum of three accepted tasks per tasker per Africa/Lagos calendar day across platform and campaign assignments.
- The daily limit counts all assignments started that day, including assignments later rejected or cancelled, to prevent bypassing the limit by retrying.
- Existing unique `(task_id, tasker_id)` assignment constraint is retained. Removed the URL-wide uniqueness index and duplicate URL restriction so the same destination can be used by different tasks, while the same task cannot be accepted twice by one tasker.
- Task history includes completion timestamps and shows a warm amber completed marker with the date and time.
- Product-to-Trash confirmation uses an in-app dialog rather than the browser's native confirm prompt.

## Migration to apply
`supabase/migrations/20261214000400_tasker_auto_credit_and_daily_limit.sql`

The migration has not been run against the live Supabase project. Apply it through the project's normal migration process before deploying the matching application code.

## Verification limits
- `npm run typecheck` could not complete because the local installation is missing Node, React, and React DOM type definitions.
- `npm run build` could not run because the local installation does not contain the Next.js executable.
- Live wallet crediting, daily-limit concurrency, and browser playback must be tested in the deployed environment.
- Native browser prompts remain in some unrelated backoffice workflows (campaign rejection, staff access revocation, password reset, payout mode switching, rich-text link insertion, and task rejection). They have not all been converted in this update, so this package does not claim that every system confirmation is now app-owned.

## TikTok watch gate update (2026-12-14)
- TikTok task popup now has an explicit Start watching action.
- The completion action stays disabled until at least 30 seconds have elapsed on the in-app task timer (or a longer creator-configured minimum).
- The tasker must then click “I have watched this video” to submit completion.
- Important limitation: TikTok's cross-origin embed does not expose dependable playback-position events to this app. The timer starts only after the tasker presses Start watching and cannot prove the TikTok video itself remained in active playback. Treat this as an elapsed-time gate, not verified watch time, until TikTok offers a supported playback signal or Webendy uses an approved first-party video player with measurable playback.
