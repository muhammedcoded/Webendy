# Webendy implementation update

## Homepage
- Reworked How Webendy Works into five journeys: earn with tasks, advertise with Webendy taskers, shop online, find or offer services, and manage an online business.
- Expanded the advertiser section for artists, YouTubers, website owners, businesses, content creators, app developers and AI tool owners.
- Added dedicated Online Marketplace, Services Marketplace and Manage Your Business homepage cards.
- Updated the airtime/data section to describe the Tasker dashboard purchasing feature instead of showing it as coming soon.
- Removed the outdated Premium hosting/server benefits coming-soon item.

## Tasker dashboard
- Added Services to the Tasker navigation and a database-backed Services Marketplace page with listing creation, search, category filtering and owner listing management.
- Added Cheap Airtime & Data navigation and a responsive purchasing page with network selection, data bundle selection, phone validation, amount summary, purchase feedback and recent transaction history.

## Super Admin
- Added Airtime & Data Settings to the Backoffice navigation and a dedicated settings workspace.
- Added controls to enable/disable VTU purchases, set Webendy markup and enable/disable individual mobile networks.
- Added credential-presence checks without exposing API secrets and recent VTU transaction monitoring.
- Added Services Marketplace moderation to Backoffice management.

## Backend and database
- Added server-only ClubKonnect API helper and catalogue, purchase, callback and transaction status routes.
- Added atomic Task Wallet reservation and idempotent refund ledger workflows.
- Unknown provider outcomes remain pending and are reconciled through callback or the protected cron endpoint. They are not prematurely refunded.
- Added migrations 012 for VTU and 013 for service listings.
- Preserved the previous Super Admin manual password change route and UI.

## Deployment steps
1. Apply the corrected migration 011 if it has not already been successfully applied.
2. Apply migrations 012 and 013.
3. Confirm the existing ClubKonnect Railway variables are available to the deployed server.
4. Set `CLUBKONNECT_CALLBACK_URL` to `https://YOUR-WEBENDY-DOMAIN/api/vtu/callback` if not already configured.
5. Configure Railway Cron to call `/api/cron/vtu-reconcile` with the existing `CRON_SECRET`.
6. Enable purchases in Backoffice only after a low-value live test and callback/reconciliation checks pass.

## Validation status
- Source changes and SQL migrations were authored in this update.
- A local TypeScript check and production build could not be completed because dependency installation timed out and the runtime has incomplete `node_modules` type packages.
- No live ClubKonnect, Railway or Supabase request was performed. Live provider and database behavior must be verified after deployment.
