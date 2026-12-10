# Webendy platform update: 10 December 2026

This package builds on the supplied Webendy source. It includes:
- Backoffice News & Feeds article creation, editing, publishing and deletion for authorized staff.
- A platform-task creation form with a generic destination URL, reward, quantity and all-subscriber/Premium audience setting.
- A global maximum of ten platform-task records created per Nigeria calendar day.
- A stable daily feed assigning up to five newly created platform tasks to each eligible active subscriber.
- Server-side checks for active subscriptions, Premium-only task access, one tasker reward per content URL, and a maximum of five combined platform/campaign task acceptances per Nigeria calendar day.
- Shop and product write restrictions requiring an active subscription.
- Tasker dashboard loading of the daily platform-task feed.

## Required Supabase action

Run this migration once in Supabase SQL Editor:

`supabase/migrations/20261210000200_daily_tasks_subscriptions_premium_and_news.sql`

Do not rerun it if it has already completed successfully.

The migration assumes the existing migrations in this project have already been applied, including:
- `20261209000050_task_uploader_role.sql`
- `20261209000100_platform_tasks_and_task_uploader.sql`
- `20261208001800_earnings_withdrawal_allocations.sql`

If those are not applied, apply the original pending migrations in chronological order first.

## Deployment

1. Back up the current project and database.
2. Extract this ZIP.
3. Copy the `Webendycode` folder contents over the existing project, replacing matching files.
4. Keep `.env.local`, `.git`, and existing Railway secrets.
5. Run `npm run typecheck` and `npm run build`.
6. Apply the SQL migration in Supabase.
7. Push the source to GitHub and deploy through Railway.

## Important verification still required

- This environment did not have the project's npm dependencies installed, so a complete TypeScript/build run was not performed.
- Test tasker daily allocations with two different active accounts and verify they each receive a stable selection of up to five tasks.
- Test Starter and Premium accounts, including a Premium-only task.
- Test a sixth task acceptance across both campaign and platform task types.
- Test that duplicate content URLs cannot be claimed twice by the same tasker.
- Existing withdrawal allocation SQL already reserves earning rows when a withdrawal is requested and marks them paid when Finance records a successful payout. Test both paid and failed/reversed flows against your live schema before enabling real transfers.
- Full bank account number display in Finance has not been added in this package. The existing bank account table stores encrypted account numbers; exposing them requires an authorized server-side decryption endpoint and careful role checks.
- Existing referral qualification logic still needs a subscription check for the referring account before crediting an affiliate reward. The shop and task participation gates are included here, but referral enforcement is not claimed complete.
- Platform tasks created from news articles can use the article URL as their destination URL. A direct article selector/link association is not yet implemented in the creation form.
- The new platform task form supports a general URL. It does not prove a user actually followed, liked, installed, or attentively watched external content. Proof review or authorized provider APIs are still required for those actions.
