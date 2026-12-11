# Webendy Tasker Marketplace, My Business and Withdrawal Update
Date: 11 December 2026

## Included
- Replaced the Tasker sidebar item "Promote Business" with "Market".
- Added a dedicated `/dashboard/market` business directory page.
- Market lists published business profiles, not the logged-in user's own profile only.
- Search across business names, descriptions and locations.
- Category filtering.
- Nine business cards per page, three columns on desktop, responsive two-column mobile layout.
- Published product catalogue below the business directory, with seller information and WhatsApp contact links.
- My Business remains the logged-in user's own business management page.
- Added Go to Market link to My Business.
- Added business and product category selection.
- Improved My Business profile, summary cards, tabs and product cards.
- Replaced the plain withdrawal form with a confirmation modal.
- Withdrawal amount defaults to the selected wallet's available balance, without a preset ₦6,000 amount.
- Switching wallet source recalculates the amount: task balance, affiliate balance, or combined balance.
- Affiliate-only withdrawal shows a red threshold warning below ₦6,000 and blocks invalid submissions.
- The modal displays the payout weekday and next scheduled payout date.
- Client-side balance validation prevents requesting more than the selected wallet balance. The existing Supabase withdrawal RPC remains the final server-side authority.
- Preserved the previous TypeScript fixes.

## Required Supabase migration
Run once in Supabase SQL Editor:
`supabase/migrations/20261211000100_marketplace_categories.sql`

This adds `category` columns to `business_profiles` and `products`, plus indexes. It is required because Market now filters by category.

## Deployment workflow
1. Extract this ZIP.
2. Copy the contents of `Webendycode` into your existing Webendy project, replacing matching files.
3. Preserve `.env.local`, `.git`, and Railway configuration/secrets.
4. In VS Code terminal run `npm install`.
5. Run `npm run typecheck`.
6. Run `npm run build`.
7. If both pass, commit and push through GitHub Desktop.
8. Railway deploys from GitHub.
9. Apply the Supabase migration once.

## Verification
- `npm run typecheck` completed successfully in this environment after the final changes.
- TypeScript/TSX syntax scan: 57 files, zero syntax diagnostics.
- Next.js build could not complete in this environment because its Linux SWC binary was missing and the runtime could not reach npm registry to download it. Your Windows `npm install` should install the matching Windows SWC package before you run `npm run build`.
- The new Market page requires the Supabase migration above. Existing RLS policies must allow authenticated Taskers to read published business profiles and published products.
- No change was made to the existing Supabase withdrawal RPC. It already calculates the next Tuesday/Friday payout date and reserves the requested wallet balances. The UI shows the scheduled run; Finance processing remains unchanged.
