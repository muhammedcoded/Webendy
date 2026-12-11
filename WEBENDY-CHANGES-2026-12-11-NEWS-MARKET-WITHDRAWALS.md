# Webendy update: news, marketplace, withdrawals and finance visibility

## Included source changes
- Removed the Proof Submissions tab from the visible Tasks & Earnings navigation for now. The page opens on Create Platform Task.
- News editor now opens from a Create News Article button in a scrollable modal. Existing title, slug, category, tags, excerpt, featured image upload, rich-text formatting, draft/publish/archive, edit and delete actions remain available. Article list now displays 10 entries per page with search and pagination.
- Corrected withdrawal threshold logic: the ₦6,000 minimum applies to task earnings, not affiliate earnings. Affiliate-only withdrawals have no minimum. Task + affiliate withdrawals require the task wallet to meet the ₦6,000 threshold. The amount field auto-fills from the selected wallet balance.
- Updated referral qualification configuration to 40% of the qualifying active paid subscription, producing ₦2,000 on ₦5,000 and ₦6,000 on ₦15,000. The referral screen reads recorded referral earning amounts rather than multiplying every referral by a fixed ₦2,000.
- Marketplace business cards now expose a View business action, business detail view, all products for that business, and per-product WhatsApp chat links.
- Business profile editor supports uploading a logo and cover image to a new owner-scoped path in the public-read `business-assets` bucket.
- Finance payout table obtains full account numbers through a server-only endpoint that checks active Finance/Super Admin role and decrypts account numbers with `BANK_ACCOUNT_ENCRYPTION_KEY`. The database continues storing encrypted account numbers, not plaintext.

## Required Supabase migration
Run `supabase/migrations/20261211000300_business_media_and_affiliate_rate.sql` once in the Supabase SQL Editor. It adds `business_profiles.cover_url`, creates the business-assets bucket and owner storage policies, and sets the referral calculation mode to 40%.

## Paystack automatic payouts
The existing server route can initiate a Paystack transfer from the integration balance when `PAYSTACK_TRANSFER_ENABLED=true`. The Finance screen still initiates transfers manually. Do not enable live automated transfers until Paystack has enabled Transfers for the live account, live bank-account recipient verification has been tested, sufficient Paystack balance is available, and transfer webhooks plus failure/reversal reconciliation have been verified.

## Validation
The package was edited from the latest supplied Webendy source package. Dependencies are not installed in this runtime, so a local TypeScript check and Next.js production build could not be run here. Run `npm install`, `npm run typecheck`, and `npm run build` in your normal update workflow before pushing to GitHub/Railway.

## Additional wallet styling and payout processing mode
- Added a dedicated responsive wallet layout, styled primary/secondary actions, balance donut proportional to task and affiliate balances, readable transaction table, and a clear task-only ₦6,000 threshold explanation. Affiliate wallet balance is explicitly shown as having no minimum.
- Withdrawal success notice now includes the actual scheduled payout weekday and date, and explains the 24-hour processing window after that scheduled run.
- Added a Super Admin-only Manual / Automatic payout mode control. Manual remains the default. Finance Admin can view payout processing mode but cannot change it.
- Added `/api/cron/payouts`, which submits pending withdrawals whose scheduled date has arrived when automatic mode is enabled. Paystack webhook events remain responsible for final paid/failed/reversed reconciliation.
- Added migration `20261211000400_payout_processing_mode.sql` to initialize the mode safely without overwriting an existing Super Admin choice.

### Automatic payout deployment requirements
Set `CRON_SECRET` to a long random secret. Configure a Railway Cron service to call `GET /api/cron/payouts` on a frequent schedule (for example every 15 minutes) with `Authorization: Bearer <CRON_SECRET>`. The endpoint only submits requests whose `scheduled_for` date is due. Keep `PAYSTACK_TRANSFER_ENABLED=true` only after Paystack live Transfers are enabled, verified recipients are present, the Paystack balance is funded, and transfer success/failure/reversal webhooks have been tested. The Super Admin control stays disabled while the Paystack transfer feature flag is off.
- The Marketplace now also opens individual product details through a dedicated product view, with a per-product WhatsApp conversation link when the seller has a WhatsApp number. My Business displays its saved cover image as well as its logo.
- News article creation stays open when the user clicks the backdrop, supports pasting text into the article editor, and numbers each row across paginated results. It closes after a successful save/publish action.
