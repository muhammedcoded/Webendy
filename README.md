# Webendy Production Foundation

This repository is the first production-integration foundation for the existing Webendy UI. It preserves the public homepage, existing dashboard visual systems, advertiser workspace, Super Admin workspace and Finance Department while replacing the old demo authentication mechanism with Supabase Auth and adding a production database/payment foundation.

## Important status

This is the production-integration handoff for Webendy. Demo login endpoints, demo credentials and seeded dashboard sample records have been removed from the operational portals. Authentication now uses Supabase Auth, role-aware middleware and database-backed profiles. The Customer/Tasker, Advertiser, Super Admin and Finance workspaces have been connected to live Supabase queries and controlled RPC actions for the core workflows.

The included code is not yet certified for public launch. Dependency installation and a full Next.js production build could not be completed in this environment because package installation timed out. The TypeScript/JSX syntax pass completed successfully, but the project still requires a successful `npm install`, `npm run build`, SQL migration run and end-to-end staging QA in your environment.

Do not enable live Paystack transfers until the business account is approved for transfers, bank recipient creation is tested, payout webhooks and reversals are verified, and Finance has completed a full staging cycle. `PAYSTACK_TRANSFER_ENABLED` must remain `false` initially.

## Stack

- Next.js 15 App Router + TypeScript
- Supabase Auth with `@supabase/ssr`
- Supabase PostgreSQL, Row Level Security, Storage and Realtime-ready schema
- Paystack server-side transaction initialize/verify/webhook flow
- Resend configuration placeholder for transactional email
- Railway deployment with standalone Next.js output
- Cloudflare for DNS and edge security

## Local setup

1. Install Node.js 20.9 or newer (Node 22 is recommended).
2. Create a Supabase project.
3. Copy `.env.example` to `.env.local` and fill in the Supabase URL and anon/publishable key. Add the service-role key only to the server environment.
4. Install dependencies:

   ```bash
   npm install
   ```

5. Run the SQL migrations in `supabase/migrations/` in filename order using Supabase SQL Editor. Do not skip a migration.
6. Configure Supabase Auth URL settings as described below.
7. Start the app:

   ```bash
   npm run dev
   ```

8. Open `http://localhost:3000`.

## Railway deployment

1. Push this repository to GitHub and create a new Railway project from the repository.
2. Use the repository root as the service root. `railway.toml` defines the Nixpacks build, `npm run build`, `npm run start` and `/api/health` health check.
3. Add every value from `.env.example` in Railway Variables. Use the production Supabase project URL and keys, not staging keys.
4. Set `NEXT_PUBLIC_APP_URL` to the exact production HTTPS domain. Add that domain and the Supabase callback URL to Supabase Auth URL Configuration.
5. Keep `PAYSTACK_SECRET_KEY` on the Paystack test key and keep both transfer flags false while testing.
6. Deploy and confirm `/api/health` returns `{ "ok": true }`. Then test signup, confirmation email, login, role redirects and database reads.
7. Create a separate Railway environment and separate Supabase project for staging. Do not share service-role keys between staging and production.

### Scheduled campaign activation

Create a Railway Cron service or scheduled job that calls this URL every five minutes:

```bash
curl -fsS -H "Authorization: Bearer $CRON_SECRET" "$NEXT_PUBLIC_APP_URL/api/cron/activate-campaigns"
```

Use the same `CRON_SECRET` value in the cron service. Never expose it as a `NEXT_PUBLIC_` variable. The cron only activates scheduled campaigns; it does not automatically initiate bank payouts.

## Supabase setup

### 1. Create project

Create a new Supabase project for Webendy. Select a secure database password and keep it in your password manager. Do not reuse the production project for development/testing.

### 2. Run migrations

Open **SQL Editor → New query**. Run each file in this order:

1. `supabase/migrations/20261208000100_production_foundation.sql`
2. `supabase/migrations/20261208000200_secure_workflows.sql`
3. `supabase/migrations/20261208000300_storage_and_rpc_hardening.sql`
4. `supabase/migrations/20261208000400_add_advertiser_wallet_enum.sql`
5. `supabase/migrations/20261208000500_advertiser_wallet_workflow.sql`
6. `supabase/migrations/20261208000600_payout_webhook_permissions.sql`
7. `supabase/migrations/20261208000700_combined_friday_withdrawals.sql`
8. `supabase/migrations/20261208000800_campaign_approval_and_task_controls.sql`
9. `supabase/migrations/20261208000900_advertiser_assets_and_metrics.sql`
10. `supabase/migrations/20261208001000_advertiser_and_support_actions.sql`
11. `supabase/migrations/20261208001100_wat_scheduling_and_task_retries.sql`
12. `supabase/migrations/20261208001200_payout_reversal_and_audit.sql`
13. `supabase/migrations/20261208001300_advertiser_wallet_campaign_checkout.sql`
14. `supabase/migrations/20261208001400_manager_readonly_finance.sql`
15. `supabase/migrations/20261208001500_campaign_draft_sync.sql`
16. `supabase/migrations/20261208001600_campaign_checkout_validation.sql`
17. `supabase/migrations/20261208001700_admin_management_controls.sql`
18. `supabase/migrations/20261208001800_earnings_withdrawal_allocations.sql`
19. `supabase/migrations/20261208001900_campaign_audience_matching.sql`
20. `supabase/migrations/20261208002000_user_saved_items.sql`
21. `supabase/migrations/20261208002100_single_active_tasker_subscription.sql`
22. `supabase/migrations/20261208002200_workflow_notifications.sql`
23. `supabase/migrations/20261208002300_tasker_premium_price.sql`

Run each migration once, in order. If a migration errors, stop and send the complete error before running later files. Do not repeatedly run a partially failed migration without checking which statements committed.

The migrations create:

- Profiles, account roles and audit logs
- Platform settings and task catalog
- Starter/Premium subscription plans and subscriptions
- Advertiser campaigns, campaign tasks and campaign orders
- Task assignments and proof verification
- Referrals and affiliate rewards
- Separate task, affiliate and advertiser wallets
- Immutable wallet ledger, earning balances and withdrawal-to-earning allocations
- Bank accounts, payout requests and payout status controls
- Paystack payment transactions, webhook event log and refunds
- Business profiles, products, conversations, messages, news, saved items, support and notifications
- Staff invitation, account status, product moderation, platform setting and audit controls
- Campaign audience matching against tasker profile details
- Private/public Supabase Storage buckets and access policies

All currency values are stored as integer kobo. The client cannot directly update wallet balances or financial ledger entries. Financial changes are performed through trusted SQL functions and server-side payment handlers.

### 3. Configure Supabase Auth

In **Authentication → URL Configuration**:

- Site URL for local development: `http://localhost:3000`
- Add redirect URL: `http://localhost:3000/auth/callback`
- Add the Railway production URL plus `/auth/callback` after Railway generates the domain.
- Add the final custom domain callback URL when Cloudflare DNS is connected.

Enable email confirmations. Configure your SMTP provider before inviting real users. Google OAuth can be enabled in Supabase Auth after adding Google credentials and the Supabase callback URL. The Google button in the login UI uses Supabase OAuth.

### 4. Create the first Super Admin

1. Start the app locally.
2. Register your personal administrator email through `/signup` and verify the email.
3. Open `supabase/bootstrap/01_first_super_admin.sql`.
4. Replace `REPLACE_WITH_YOUR_ADMIN_EMAIL` with the exact email you registered.
5. Run the SQL once in Supabase SQL Editor.
6. Sign out and sign in again at `/backoffice/login`.

Public signup can only create Tasker or Advertiser roles. It cannot create Finance Admin, Manager, Support Admin or Super Admin accounts. The first Super Admin provisions staff accounts.

After signing in as Super Admin, open **Backoffice → Admin Users & Roles** and invite Finance Admin, Manager or Support Admin by email. Staff receive a Supabase invitation and must verify their email before access is activated. The Super Admin can revoke non-Super-Admin staff roles from the same screen. Never share the Super Admin SQL or service-role key.

### 5. Task reward configuration

The approved advertiser task catalogue starting prices from the UI have been seeded. Tasker reward amounts are deliberately set to zero until the final reward schedule is confirmed and configured by Super Admin. A task cannot be published/accepted while its tasker reward is zero. This prevents the platform from accepting paid work with an undefined payout cost.

Configure `task_catalog.tasker_reward_kobo` in Backoffice → Tasks & Earnings → Task Catalogue & Rewards before launching campaigns. The ₦6,500 task earnings cap is stored in `platform_settings`, but its enforcement period remains intentionally unconfigured. Decide whether it is daily, weekly, monthly or per-task before enabling cap enforcement.

### 6. Financial rules already represented

- Affiliate referral reward: ₦2,000
- Minimum affiliate withdrawal: ₦6,000
- Affiliate-only payout run: Tuesday
- Task + affiliate combined payout run: Friday
- One withdrawal request per user per weekly cycle
- Separate task and affiliate wallets
- Tasker Starter: ₦5,000 monthly
- Tasker Premium: ₦15,000 monthly
- Advertiser platform fee: 5%
- VAT setting: 7.5%
- Task earnings cap: ₦6,500, enforcement period requires confirmation

The current withdrawal workflow supports affiliate-only requests for Tuesday and task-only or combined task + affiliate requests for Friday, using the Africa/Lagos calendar week. Task and affiliate wallet balances remain separate; combined payouts debit both wallets atomically. Each withdrawal allocates the corresponding earning rows. Earnings move to Processing when reserved, Paid after a confirmed transfer, and Available again if a transfer fails or is reversed.

## Paystack setup

1. Start with Paystack **test** keys only.
2. Set `PAYSTACK_SECRET_KEY` in `.env.local` and Railway staging variables.
3. Set `NEXT_PUBLIC_APP_URL` to the public app URL, without a trailing slash.
4. Configure Paystack webhook URL:

   `https://YOUR_PUBLIC_DOMAIN/api/payments/paystack/webhook`

5. The webhook verifies the `x-paystack-signature` HMAC SHA512 signature against the raw request body and re-verifies successful transactions with Paystack before fulfilling them. It also handles failed charges, successful transfers, failed transfers and reversed transfers. Advertisers can pay for campaigns through Paystack or their advertiser wallet.
6. Test card payments, failed payments, duplicate webhook delivery and browser-close-after-payment scenarios.
7. Bank account details are resolved through Paystack and encrypted at rest using `BANK_ACCOUNT_ENCRYPTION_KEY`. Generate a 32-byte key with `openssl rand -hex 32` and keep it private.
8. Leave `PAYSTACK_TRANSFER_ENABLED=false` until Paystack transfers are enabled for the business account and the full payout flow is tested.

Never expose the Paystack secret key or Supabase service-role key in a `NEXT_PUBLIC_` variable, browser bundle, GitHub commit or screenshot.

## Railway deployment

### Recommended environment separation

Create two Railway environments:

- **Staging**: connected to a separate Supabase staging project and Paystack test key.
- **Production**: connected to the production Supabase project and Paystack live key only after staging sign-off.

Deploy the GitHub repository as a Railway service. Configure:

- Build command: `npm run build`
- Start command: `npm run start`
- Healthcheck path: `/api/health`

Railway supplies the `PORT` environment variable. Next.js listens on it through `next start`.

### Railway variables

Add these variables in the Railway service's Variables tab. Do not commit actual values to GitHub.

| Variable | Required | Notes |
|---|---|---|
| `NEXT_PUBLIC_SUPABASE_URL` | Yes | Supabase project URL |
| `NEXT_PUBLIC_SUPABASE_ANON_KEY` | Yes | Supabase anon/publishable key |
| `SUPABASE_SERVICE_ROLE_KEY` | Yes | Server-only secret |
| `NEXT_PUBLIC_APP_URL` | Yes | Railway URL initially, custom domain later |
| `PAYSTACK_SECRET_KEY` | For payments | Test key in staging, live key in production |
| `BANK_ACCOUNT_ENCRYPTION_KEY` | Yes | 64-character hex key |
| `PAYSTACK_TRANSFER_ENABLED` | Yes | Keep `false` until payout activation and testing |
| `NEXT_PUBLIC_PAYSTACK_TRANSFERS` | Yes | Set `false`; set `true` only when server transfer flag is also enabled |
| `CRON_SECRET` | Yes | Generate with `openssl rand -hex 32`; protects scheduled campaign activation |

After setting variables, deploy/redeploy the service. Configure Supabase Auth SMTP and email templates for verification, password reset and staff invitations. Configure the generated Railway domain in Supabase Auth redirect URLs and Paystack webhook settings. Then connect the custom domain through Cloudflare DNS.

## Core workflows now connected

- Supabase Auth sign-up, sign-in, email confirmation, password reset and role-aware routing.
- Customer/Tasker profile, task discovery, campaign audience matching, task acceptance, proof submission and reviewed task rewards.
- Separate task and affiliate wallets, ledger-backed referral rewards and withdrawal allocations.
- Advertiser campaign drafts, task selection, budget calculation, Paystack checkout and advertiser-wallet checkout.
- Super Admin campaign approval and task submission review, including configurable tasker reward rates.
- Finance dashboard, payout queue, earnings, revenue separation, transactions, subscriptions, refunds listing, bank accounts, exports and user payout history.
- Finance manual payout status updates and guarded Paystack transfer initiation, including failed and reversed transfer handling.
- Staff invitations and revocation, user account status controls, business/product moderation, platform settings and audit records.
- Customer support ticket creation and staff replies, news feed and saved articles, business profiles and products.

## Remaining launch work and explicit limitations

1. **Build verification:** Run `npm install` and `npm run build` locally or on Railway. This environment could not complete dependency installation, so do not treat the syntax pass as a production build.
2. **Email delivery:** Configure Supabase SMTP/Resend templates for confirmation, password reset, staff invitation, receipts and payout notifications. The app uses Supabase Auth email flows; custom transactional notifications still need delivery templates.
3. **Tasker earnings cap:** The ₦6,500 cap is stored as a platform setting, but the cap period is not defined. Confirm daily, weekly, monthly or per-task before enforcing it.
4. **Tasker subscription gating:** Subscription checkout and referral qualification are implemented. Whether an active subscription is mandatory before accepting tasks has not been enforced because that rule needs confirmation.
5. **Messaging:** The customer Messages screen is an empty state. Conversation creation, inbox/realtime delivery and unread counts still need implementation.
6. **Refund operations:** Refund records are visible in Finance, but initiating and reconciling Paystack refunds still needs a dedicated workflow.
7. **Payout automation:** Payout dates are calculated and queued, but Finance must review and initiate transfers. Automated batch processing, reminders and retry reconciliation are not enabled.
8. **Campaign scheduling:** Configure a Railway cron service to call `/api/cron/activate-campaigns` with `Authorization: Bearer $CRON_SECRET`. Use a schedule such as every 5 minutes. Do not expose the secret in client code.
9. **Audience profile completion:** Targeted campaigns use age, gender, country/state/city, interests, language and preferred devices. Taskers must complete these profile fields to qualify for campaigns with matching filters.
10. **Final QA:** Test every role using separate accounts in Supabase staging, including RLS, Paystack test payments, duplicate webhooks, failed/reversed transfers, wallet balances, referrals, campaign spend and task approvals.

Do not announce the platform as fully live until build verification, SQL migrations, staging tests, email delivery and payment reconciliation are complete.

## December 9 platform task and Task Uploader update

After deploying the application update, run these two migrations in order in the Supabase SQL Editor:

1. `supabase/migrations/20261209000050_task_uploader_role.sql`
2. `supabase/migrations/20261209000100_platform_tasks_and_task_uploader.sql`

The first migration adds the `Task Uploader` staff role. The second adds Webendy-created platform tasks, one-time per-account task assignments, subscription checks at the database level, review-before-credit rewards, and task catalogue activation/reward controls. The second migration also sets an initial tasker reward for preloaded advertiser task types that previously had a zero reward. Review those rates in Backoffice before accepting live advertiser campaigns.

### Required Railway URL setting

Set `NEXT_PUBLIC_APP_URL` to the canonical production URL, with no trailing slash, for example `https://webendy-production.up.railway.app`. This value is used when signup, password reset and staff invitation links are generated. After changing it, redeploy the service and request a fresh confirmation email. In Supabase Authentication URL Configuration, set the Site URL to the same production URL and allow `/auth/callback` as a redirect URL.

### Paystack

The current checkout flow initializes payments server-side using `PAYSTACK_SECRET_KEY` and `NEXT_PUBLIC_APP_URL`. A separate public Paystack key is not required for the redirect-based checkout used by this application. Keep the secret key private in Railway Variables.

### Video task verification note

Video tasks embed the supplied YouTube video and show a session timer before allowing submission. The timer is a client-side activity signal, not cryptographic proof of attentive viewing or a guarantee of third-party platform engagement. Video submissions remain subject to manual review before rewards are credited.

### Staff access

Super Admin can invite Finance Admin and Task Uploader staff from Backoffice → Admin Users & Roles. Both use the secure Backoffice login at `/backoffice/login`. Finance Admin is redirected to the Finance workspace. Task Uploader is redirected to Tasks & Earnings and can access advertiser campaign requests and platform task operations, but not finance settings or payout pages.
