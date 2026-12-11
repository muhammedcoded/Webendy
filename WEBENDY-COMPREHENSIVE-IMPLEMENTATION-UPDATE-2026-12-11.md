# Webendy implementation update

## Changes applied in this source package

### Homepage
- Updated the tasker hero to the requested digital-task opportunity headline and supporting description.
- Removed sample lifetime/total earnings and fixed reward figures from the hero artwork so they cannot be mistaken for guaranteed income.
- Removed unsupported social-proof counts and claims.
- Retained advertiser and tasker entry points.
- Kept the earning-category and subscription-benefit sections from the preceding update.

### Campaign allocation and checkout
- Added database fields for the task reward pool and platform revenue on campaigns and campaign orders.
- Updated campaign checkout validation to allocate 70% of the campaign budget to task rewards and 30% to platform revenue.
- VAT is calculated separately on the platform-revenue allocation.
- Campaign task reward commitments are validated against the 70% pool before checkout.
- Updated advertiser-wallet checkout and Paystack order initialization to persist the allocation split.
- Payment gateway processing fees are not fabricated or embedded as an assumed percentage. Configure/confirm actual Paystack fee treatment before charging or reporting a pass-through fee.

### Withdrawals
- Updated the secure transaction-PIN withdrawal wrapper to enforce Starter task-wallet minimum ₦2,350 and Premium task-wallet minimum ₦7,050.
- The threshold is derived from the last successfully activated plan, including after subscription expiry.
- Affiliate wallet minimum is zero. The existing affiliate payout schedule is retained.
- Combined wallet withdrawals are disabled in the secure wrapper so task and affiliate balances remain separate.
- Existing bank-account verification, transaction PIN, idempotency and payout workflow remain in place.

### Referrals
- Referral rewards now depend on the plan that was successfully activated by the referred user.
- Starter direct referral reward: ₦2,000.
- Premium direct referral reward: ₦6,000.
- The existing referral record and ledger idempotency keys prevent duplicate reward credits.

### Premium featured products
- Added product featured state and expiry fields.
- Added a transactional database function for Premium members to use up to five free featured product placements per calendar month.
- Added an authenticated API route that calls the database function.
- The product-management screen still needs a visible Feature action wired to this endpoint before the capability is discoverable in the UI.

### ClubKonnect setup
- Added server-only Railway environment variable names to `.env.example`.
- Added `CLUBKONNECT-INTEGRATION-SETUP.md` with official provider API references and setup steps.
- ClubKonnect's official documentation confirms the account-specific UserID/APIKey, airtime and data endpoints, catalogue endpoints, transaction query and callback pattern.
- Live purchases are not enabled in this package. They need your account credentials, provider wallet funding, live catalogue validation, purchase ledger/reservation/refund workflow, and confirmed callback handling. The app must not claim an order succeeded merely because the provider accepted it.

## Database migration to apply

Apply migrations in chronological order, including:

`supabase/migrations/20261211001100_webendy_financial_rules_and_premium_features.sql`

Do not apply only this migration to a database that has skipped earlier project migrations.

## Important work still required before production

This package is a source-code update, not a live deployment. The following are not represented as completed:
1. ClubKonnect live purchase flow and transaction reconciliation, pending your private provider credentials and test account.
2. Visible product Feature button in the shop management UI.
3. Airtime/data purchase UI, checkout and receipts.
4. Full server-side category entitlements and task filters for every homepage task category.
5. Service marketplace purchase/contact workflow end-to-end.
6. Admin UI controls for the new financial settings.
7. End-to-end testing against your Supabase project, Paystack test account and Railway deployment.
8. A full Next.js production build. A TypeScript check was attempted but cannot complete because project dependencies and Next.js type declarations are not installed in this source package. No successful build is claimed.

## Security and launch checklist
- Keep `CLUBKONNECT_API_KEY`, `CLUBKONNECT_USER_ID`, `PAYSTACK_SECRET_KEY` and Supabase service-role keys server-side.
- Apply migrations to staging first and test all payment, payout, referral, campaign and feature flows with test accounts.
- Verify campaign allocation math and all ledger balances before production.
- Configure the ClubKonnect account, confirm callback delivery and test provider failure/reversal cases before exposing purchases.
