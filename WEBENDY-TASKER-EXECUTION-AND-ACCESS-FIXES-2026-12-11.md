# Webendy task execution, Task Uploader access and dashboard fixes

## Task Uploader Backoffice access
- Added `task_uploader` to the application staff role union and staff role checks.
- Backoffice login now accepts an active `task_uploader` profile.
- Task Uploader users are sent to `/backoffice/tasks` after login.
- Middleware allows Task Uploader access only to Tasks, News, Support, Notifications and the Backoffice task landing route. It redirects other Backoffice destinations to Tasks.
- This does not promote a Task Uploader to Super Admin.

## Task execution
- Tasker data loading now fetches platform task assignments as well as campaign assignments. Previously claimed platform tasks can therefore display their actual state instead of remaining available.
- Task action modal displays the task instructions and destination.
- Website, social, app-install and music tasks have a destination action that opens in a new tab, followed by an explicit completion confirmation.
- YouTube/video watch tasks can display an embedded player and a visible elapsed-time counter.
- Video/file upload tasks accept evidence uploads and remain in staff review.
- Action-based platform tasks call a server-side completion RPC that checks the server elapsed time from claim, task availability, assignment ownership, task quantity and one-time assignment state before crediting the task wallet.
- Rewards are credited through the existing wallet ledger/earnings path, using an idempotency key. Approved assignments cannot be credited a second time.
- Video/file proof is uploaded to a private `task-proofs` bucket. Staff reviewers receive short-lived signed links.

## Product management
- Added a real Products page instead of falling through to the personal settings page.
- Includes product search, 10-item pagination, add, edit, move-to-trash and restore.
- Existing product images are retained when editing without selecting replacements. Up to five images remain supported.

## Subscription and settings
- Added a Tasker subscription page showing the active plan and Starter/Premium choices.
- Removed the preferred-device field from the visible profile form while retaining stored preference data for task matching.

## Two-factor authentication
- Added a TOTP challenge screen for Tasker dashboard and Backoffice routes.
- After a verified authenticator factor is enrolled, middleware requires AAL2 before allowing access to those areas.
- Existing transaction PIN setup and bank-account verification checks remain in place.

## Dashboard presentation
- Added independent scroll regions for the home task list and marketplace panel.
- On mobile, home marketplace products scroll horizontally and the Explore Market link remains visible.
- Added styling for task execution, task cards, product management and subscription cards.

## Deployment and validation
- New Supabase migrations must be applied in order after the previous `20261211000500` migration.
- Full build and live Supabase/Paystack testing remain required in the deployment environment.
- External website visits, follows, installs and music plays cannot be independently verified by a browser tab opening. The current auto-credit flow requires the tasker to return and confirm completion; the server enforces the configured claim-to-completion duration and one-time reward rules. This is not proof that an external follow/install/play actually occurred.
- YouTube iframe display and the visible timer are UI-level engagement aids. Cross-origin playback cannot be treated as tamper-proof proof of watch completion without a server-verifiable player integration.

## Required deployment steps
1. Apply the new migrations in numeric order: `20261211000600`, `20261211000700`, `20261211000800`, then `20261211000900`.
2. In Supabase Authentication settings, ensure TOTP authenticator MFA is enabled. Each user must open Settings, choose Set up authenticator 2FA, scan the QR code in Google Authenticator, and verify the six-digit code. The app then requires a fresh AAL2 challenge on protected dashboard/Backoffice routes.
3. In Super Admin User Management, confirm the affected staff account has role `Task Uploader` (`task_uploader`) and status Active. The login change deliberately does not grant Super Admin access.
4. For app-install tasks, add Android and iOS store URLs. For YouTube tasks, set the watch duration. For upload/recording tasks, use a task type containing Upload or Recording, or enable the manual-review checkbox.
5. Test with a non-production task and a test Tasker account before opening the task to all subscribers.

## Validation performed in this package session
- TypeScript/TSX transpilation syntax checks passed for all changed TSX/TS files.
- CSS and SQL were inspected for structural consistency.
- Full `npm ci`, Next.js build and semantic TypeScript check could not be completed because dependency installation did not finish in the available environment. No live Supabase, storage, Auth MFA or Paystack test was performed.
