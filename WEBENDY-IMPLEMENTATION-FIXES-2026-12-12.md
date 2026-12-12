# Webendy implementation fixes: 12 December 2026

This update addresses the specific dashboard issues shown in the latest screenshots and the previously agreed Task Uploader requirements.

## Implemented in this source update

### Task Uploader and task execution
- Replaced the generic task-type text input with a task-type selector and conditional fields.
- Added task types for Website Visit, YouTube Video, YouTube Shorts, TikTok Video, Music Task, App Installation, Channel Subscription, Social Follow, Business Follow, AI Tool Testing, Survey, Product Testing, Data Entry / AI Data Tasks and Other Digital Task.
- Added relevant destination links, app-store links, music title, artist, album-artwork URL, watch/listening duration, website visit duration, reward, tasker limit, eligible subscription and task instructions.
- Separated file-upload proof from manual review so a task can require text proof and review without forcing a file upload.
- Persisted task-specific metadata in `platform_tasks.task_config`.
- Set a 24-hour expiry timestamp for newly created platform tasks.
- Website Visit tasks require at least three seconds server-side and are submitted automatically three seconds after the Tasker opens the destination.
- Tasker execution now displays music artwork/metadata and a compatible audio or Spotify embed where available. YouTube and TikTok links use supported embeds when a video identifier can be extracted.

### Earn & Rewards
- Added a dedicated Earn & Rewards page branch. `/dashboard/earn` now displays task opportunities, balances, task filters and task history rather than falling through to profile settings.

### Services Marketplace
- Split the Tasker Services area into Browse Services, Provider Workspace and My Listings views.
- Added service details, provider information, pricing, portfolio/location display and WhatsApp contact actions.
- Added a public `/services` marketplace page linked from the homepage.
- New provider listings are submitted as pending and require Super Admin/Manager publication before appearing publicly.
- Reworked the Super Admin Services Marketplace layout with summary cards, tabs, search, status filters and clearer listing/provider actions.
- Added public read permissions for published listings and verified active provider profiles.

### Airtime & Data
- Replaced the empty/unusable network dropdown with selectable circular network brand buttons for MTN, Glo, 9mobile and Airtel.
- Added a separate `cash` wallet for real-money airtime/data purchases. Task and affiliate earnings are not used for VTU purchases.
- Added Paystack checkout funding for the Airtime & Data wallet, with a return path back to the Airtime & Data page after payment verification.
- Added Airtime & Data cash wallet balance and ledger activity display.
- Updated VTU reservation and failed-purchase refund functions to debit/refund the cash wallet.
- Kept ClubKonnect API calls server-side.

## New Supabase migrations

Run these after the previously supplied migrations through `20261211001500` have been applied. Run them in this exact order:

1. `20261212000100_add_cash_wallet_enum.sql`
   Adds the `cash` wallet enum value. This is deliberately isolated so PostgreSQL commits the enum value before later migrations use it.
2. `20261212000200_vtu_cash_wallet_and_task_config.sql`
   Adds the real-money cash wallet workflow, Paystack wallet-funding fulfilment, cash-wallet VTU reservation/refunds, task configuration JSON and task expiry timestamp.
3. `20261212000300_services_public_visibility_and_review.sql`
   Enables public reading of published services and verified provider profiles, adds pending/rejected moderation statuses and grants required read/write privileges.

Do not rerun previously successful migrations. Check `supabase_migrations.schema_migrations` and apply only missing versions.

## Important operational notes

- Airtime/data funding currently uses Paystack hosted checkout. It does not create a dedicated virtual bank account for each user. The user's separate cash wallet is credited only after server-side Paystack verification/webhook fulfilment.
- The Super Admin must enable VTU and the desired networks in Airtime & Data Settings. The ClubKonnect API credentials remain server-side.
- Network IDs use ClubKonnect's standard values: `01` MTN, `02` Glo, `03` 9mobile and `04` Airtel. If ClubKonnect returns a populated catalogue, its returned names and bundle catalogue are used.
- TikTok/Spotify embed support depends on the provider's embed availability. This update does not claim independent cross-origin playback verification for every provider.

## Validation

- TypeScript/TSX syntax transpilation check: 98 source files checked, no syntax diagnostics.
- Full TypeScript semantic check: not completed because the dependency installation timed out and the local `node_modules` directory is incomplete.
- Next.js production build: not completed. `next` was unavailable after the timed-out dependency installation.
- Supabase migrations: not executed against the user's live project.
- ClubKonnect transactions: not tested with the user's Railway secrets or live provider account.

## Additional corrections: Tasker wallet, shop workspace, completion and homepage

- Removed Task Wallet funding from the Tasker dashboard. The Paystack wallet-funding API now rejects `walletType: task`; only the separate Airtime & Data cash wallet can be funded. Subscription payments remain subscription transactions.
- Restricted the Tasker Wallet page ledger query to `wallet_type = task`. The page now focuses on approved task rewards, task-only transactions and task withdrawal rules. The global Tasker wallet chip continues to show the task wallet only.
- Split the Earn and Tasks navigation roles. Earn is the opportunity discovery centre. Tasks is the member's in-progress, completed and failed task history, with no available-task tab.
- Added a real Manage My Shop workspace with shop details, product/service management links and recently added products. The business profile editor is now opened explicitly from this workspace and no longer appears as the default My Business page.
- Improved automatic platform-task completion feedback: the success view displays the credited amount, plays a short two-tone confirmation sound, refreshes task and wallet data, switches the task history to Completed, and closes automatically after five seconds. Manual-review tasks remain in review and do not display a credited reward.
- Withdrawal success now displays a dedicated `Withdrawal initiated` view and tells the member the bank account will be credited within 24 hours after processing.
- Added distinct database errors for a missing transaction PIN and an incorrect PIN. Missing PINs direct the member to Settings.
- Removed the two requested Airtime & Data helper sentences. Data bundle catalogue loading continues to retrieve the provider catalogue and render every returned bundle for the selected network.
- Added a visible close control to the News Article editor and replaced the browser-native delete confirmation with an in-app confirmation dialog.
- Updated the public homepage advertiser section with direct messaging for artists, YouTubers, website owners, businesses, app/AI tool owners and agencies. It now distinguishes campaign activity from guaranteed sales, leads, subscribers or conversions.

### Additional Supabase migration

Apply `supabase/migrations/20261212000400_transaction_pin_error_messages.sql` after migrations `20261212000100` through `20261212000300`. It updates the five-argument withdrawal RPC to distinguish a missing PIN from an incorrect PIN while retaining the existing withdrawal thresholds and payout implementation.

### Validation for this additional update

- TypeScript/TSX syntax transpilation: 98 source files checked, zero syntax diagnostics.
- Full semantic typecheck and Next.js production build were not completed because `npm ci` did not finish within the available time and the local dependency tree is incomplete.
- Supabase migration execution, live Paystack funding, live ClubKonnect catalogue/purchases, and a real task reward transaction were not tested against the user's live services. These require the deployed environment and live project access.
