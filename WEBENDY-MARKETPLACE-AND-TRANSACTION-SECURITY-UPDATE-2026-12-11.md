# Webendy marketplace, payout security and dashboard update

## Included in this package

- Marketplace is product-first: product cards are shown before the shop directory.
- Product cards expose **View product** and **Visit shop** actions. The product detail view displays the featured image plus up to four additional images and the seller's WhatsApp contact when available.
- The marketplace category control opens a left-side, independently scrollable drawer with category search.
- Dashboard loading removes a duplicate bank-account request and fetches the marketplace directory, product catalogue, owned products and daily platform tasks concurrently.
- Home dashboard product cards include a small **View product** action and a **Visit shop** action.
- Product publishing requires one featured JPG, PNG or WebP image and supports up to four optional extra images. Each image is limited to 5 MB and stored in the existing `business-assets` bucket.
- Product-created and business-profile-created/updated success messages are shown after successful database writes.
- Earn & Rewards now has styled task and affiliate balance cards and clear withdrawal guidance.
- Bank-account replacement requires the user's current password and transaction PIN. The new bank destination is verified by Paystack before the previous saved destination is deleted.
- Transaction PINs are stored as salted password hashes using `pgcrypto`, never as plaintext. The database verifies PINs before withdrawals and bank-account changes, applies a five-attempt / 15-minute lockout, and requires the old PIN to change an existing PIN.
- Settings includes Supabase Auth TOTP authenticator enrollment and verification for 2FA.

## Required Supabase migration

Run this migration after the existing migrations:

`supabase/migrations/20261211000500_transaction_pin_and_payout_security.sql`

Do not deploy the application code without applying this migration first. The new frontend calls the five-argument `request_withdrawal` RPC, and the old four-argument RPC is revoked from client roles.

## Supabase Auth 2FA configuration

TOTP enrollment and verification use Supabase Auth MFA. In the Supabase Dashboard, configure the project's MFA policy to require the desired assurance level (AAL2) for sign-in before treating 2FA as mandatory across the entire application. The app UI does not silently claim that every account has 2FA enabled.

## Bank-account replacement

The user must select the replacement bank, enter the new 10-digit account number, confirm the Webendy password, and enter their transaction PIN. The server verifies the password independently and checks the transaction PIN before calling Paystack. The old destination is removed only after the new destination has been verified and saved.

## Validation

- All TypeScript and TSX source files passed TypeScript parser syntax checks.
- A full `npm ci`, typecheck and production build could not be run in this environment because the dependency tarballs are not available in the local npm cache and the package registry was not reachable in offline mode.
- Live Supabase, Paystack and browser interactions still require staging-environment testing.
