# Webendy update validation report

## Changed areas

1. Tasker Home: product cards now have a compact View product action and a Visit shop action.
2. Marketplace: product-first listing, View product and Visit shop actions, product detail gallery, WhatsApp contact, shop directory, category chips and searchable left-side category drawer.
3. Product publishing: one featured image is required, up to four extra images are optional. Images are uploaded to the existing business-assets bucket, with JPG/PNG/WebP and 5 MB per-image validation.
4. Business and profile feedback: successful product publishing, business-profile create/update and personal-profile update now show explicit success notifications.
5. Earn & Rewards: redesigned balance summary, earning method cards and clear task-versus-affiliate withdrawal explanation.
6. Bank accounts: replacement flow prompts for the account password and transaction PIN, verifies the password server-side, checks the PIN server-side, verifies the new destination through Paystack and only then removes the old destination.
7. Security: six-digit transaction PIN is stored as a salted pgcrypto hash; old PIN required to change it; weak PINs rejected; five failed attempts trigger a 15-minute lockout. Withdrawals and bank-account operations require PIN verification.
8. 2FA: Settings supports Supabase Auth TOTP enrollment, QR/manual secret display, code verification and factor removal.
9. Performance: duplicate bank-account loading removed and marketplace/business/product queries consolidated into concurrent fetches.

## Required migration

Apply:

`supabase/migrations/20261211000500_transaction_pin_and_payout_security.sql`

Apply this migration before deploying the application. The old four-argument client withdrawal RPC is revoked; the updated client calls the five-argument version that requires a transaction PIN.

## Required configuration

- Confirm `NEXT_PUBLIC_SUPABASE_URL` and `NEXT_PUBLIC_SUPABASE_ANON_KEY` are present in the deployment environment.
- Keep `PAYSTACK_SECRET_KEY` configured for bank resolution and transfer-recipient registration.
- Supabase Auth MFA policy should be configured to require AAL2 if Webendy wants 2FA mandatory for all sign-ins. The Settings page provides real TOTP enrollment and verification, but project-wide assurance policy remains a Supabase Auth setting.

## Validation performed

- TypeScript/TSX syntax parser: 74 source files parsed, zero syntax errors.
- CSS brace balance: passed.
- New migration file presence: verified.
- Full dependency install, semantic TypeScript typecheck and Next.js production build: not completed because npm dependencies were not available in the local cache and the package registry could not be reached in offline mode.
- Live Supabase/Paystack transactions and browser-level interaction tests: not run in this environment. Test in staging before enabling live payouts.
