# Webendy Super Admin, Editorial and Task Operations Update
Date: 11 December 2026

## Source baseline
Built from the supplied `Webendy-maincorrectspace.zip`, then merged the latest Tasker Market, My Business and withdrawal changes from the previous update. Existing application files and migrations are retained.

## Implemented in this package

### Super Admin user management
- Added Edit profile actions to the Users table.
- Editable full name, username, email, primary role and account status.
- Server-side API verifies the current user is an active Super Admin.
- Email changes are applied through Supabase Auth Admin and the profile record.
- Role changes update the profile primary role and user_roles record.
- Added Reset password action. It requests a Supabase password recovery email for the account. Admins cannot read or retrieve existing passwords.
- Actions are recorded in audit_logs.

### Affiliate reward configuration
- Added platform settings for reward mode (`fixed` or `percentage`) and percentage basis points.
- Existing fixed reward amount remains configurable.
- Updated referral qualification to calculate either the fixed amount or a percentage of the referred account's active subscription amount.
- The platform settings page already supports editing JSON values, so these new settings appear there after the migration.

### News & Feeds
- Replaced the plain form with a structured editorial workspace.
- Title, editable slug, category, tags, excerpt, rich-text formatting, featured image upload, feature toggle and draft/published/archived status.
- Image uploads use the existing public `news-assets` Supabase Storage bucket.
- Article list supports search, edit, delete and preview.
- Added public `/news` feed and `/news/[slug]` article pages.
- Article HTML is sanitized through an allowlist before rendering.
- Tasker dashboard article modal now renders sanitized formatted article content and can display featured images.

### Tasks & Earnings
- Proof Submissions now combines pending campaign submissions with platform task submissions.
- Platform submissions can be approved or rejected through `review_platform_task`.
- Added a platform task management list with edit and delete actions.
- Platform task form includes minimum watch duration and maximum Taskers/completions.
- Platform task creation/edit refreshes the list.
- Added `expires_at`, set to 24 hours after task creation.
- Expired tasks are excluded from the daily task feed and cannot be claimed, even if a stale page is open.
- Added a cleanup function and conditional 15-minute pg_cron schedule to physically delete expired platform tasks when pg_cron is enabled.
- Added an authorised staff delete policy for platform tasks.

### Styling
- Added consistent admin form fields, focus states, buttons, tables, tabs and responsive layouts.
- Redesigned News & Feeds editor and article list.
- Improved task management form/list and user profile editor.
- Added responsive public news page styles.

## Required database migration
Run this new migration once in Supabase SQL Editor:

`supabase/migrations/20261211000200_super_admin_editor_task_controls.sql`

Do not rerun migrations that have already been applied. This migration:
- Adds tags and featured flags to news_posts.
- Adds affiliate fixed/percentage setting defaults.
- Adds 24-hour platform task expiry and claim guard.
- Adds cleanup function and attempts to schedule a pg_cron cleanup every 15 minutes.
- Allows Task Uploader to upload news images.
- Updates referral qualification to use configured fixed or percentage reward.

For physical automatic deletion, confirm the Supabase `pg_cron` extension is enabled. Even if pg_cron is unavailable, expired tasks are excluded from the feed and blocked from claiming, but physical cleanup will need pg_cron enabled.

## Deployment
1. Extract this ZIP.
2. Copy the contents of `Webendy-main` into your existing Webendy repository, replacing matching files.
3. Preserve `.git`, Railway configuration, and all environment variables.
4. Run the new migration once in Supabase SQL Editor.
5. In VS Code terminal run `npm install`.
6. Run `npm run typecheck`.
7. Run `npm run build`.
8. If both pass, commit and push to GitHub Desktop. Railway will deploy from GitHub.

## Verification
- `npm run typecheck` passed after all code changes.
- Next.js production build could not complete in this environment because the Linux SWC binary is not installed and outbound access to npm registry is unavailable. This is an environment limitation, not a successful build result.
- No live Supabase database, Auth email delivery, Storage upload, scheduled cron execution, or Railway deployment was performed here. Test those after applying the migration.
- Password reset delivery depends on your Supabase Auth email provider and redirect URL configuration.
- Percentage rewards are calculated against the referred user's active subscription amount at qualification time. Fixed rewards remain available as the alternative.
