# Webendy product card and task execution review

## Included source
This package is based on the supplied Webendy project snapshot and retains its existing routes, dashboards, task workflows, services marketplace, and Supabase migrations.

## Corrections in this pass
- Forced public marketplace product cards into a vertical layout: product photo first, then product name, price, seller attribution, and action below it.
- Forced Tasker dashboard marketplace product cards into the same vertical layout, with the seller displayed beneath the product name and below the photo.
- Added responsive image/card sizing for desktop, tablet, and mobile.
- Retained the task-start flow that inserts the accepted assignment into local state and opens the execution modal immediately, before refreshing dashboard data.
- Retained the unified task execution flow for website, app, social, YouTube, TikTok, Spotify, and local audio tasks.
- Retained automatic task-wallet credit through `complete_platform_task` for eligible auto-credit platform tasks, and staff review for proof/manual-review tasks.
- Retained the platform-task feed merge and subscription-tier/expiry/remaining-slot filtering, including Starter access to all-member tasks and Premium access to all-member plus Premium-only tasks.
- Included the playback-duration validation migration already present in the project: `20261214000200_platform_task_playback_reward_validation.sql`.

## Validation
- Parsed all 104 TypeScript and TSX source files with the installed TypeScript parser: zero syntax errors.
- A full `npm run build` could not be completed in this environment because dependencies were not installed. `npm ci` timed out, and `next` was therefore unavailable.
- No live Supabase connection was available. Task claiming, audio/video provider playback, and wallet credits were not exercised against the production database.

## Deployment note
The SQL migrations in `supabase/migrations` must be applied to the target Supabase project in timestamp order if they have not already been applied. In particular, the playback validation migration changes the `complete_platform_task` function signature. Do not claim production rewards are fixed until the migration is applied and a real test task is completed and its Task Wallet ledger entry is confirmed.
