# Webendy earning, homepage and subscription update

## Implemented in this source update

- Reworked public homepage positioning around advertiser-funded digital tasks and opportunities.
- Added responsive opportunity cards for AI tool testing, sponsored video, app testing, website activities, compliant social campaigns, music/artist campaigns, product testing, surveys, data tasks and professional digital work.
- Added public advertiser-funded campaign explanation showing the agreed 70% task reward allocation and 30% Webendy platform revenue.
- Added public affiliate programme explanation: ₦2,000 Starter and ₦6,000 Premium direct referral commissions, payable only after verified successful subscription payment.
- Expanded Starter and Premium public feature lists.
- Added a coming-soon airtime/data preview for MTN, Airtel, Glo and 9mobile.
- Removed the illustrative ₦6,500 potential monthly earnings claim from the homepage tasker panel.
- Added responsive CSS for all new homepage sections.
- Added migration `20261211001000_webendy_earning_rules_and_membership_settings.sql` with the confirmed commercial settings and subscription feature flags.

## Confirmed business rules represented in settings

- Affiliate withdrawal minimum: zero.
- Starter direct referral commission: ₦2,000.
- Premium direct referral commission: ₦6,000.
- Starter task withdrawal minimum: ₦2,350.
- Premium task withdrawal minimum: ₦7,050.
- Advertiser reward pool: 70%.
- Webendy platform allocation: 30%.
- VAT and payment charges: separate.
- Premium featured product allowance: five per month, non-rollover.
- Hosting: coming soon.
- Expired subscriber withdrawal plan: last successfully paid plan.
- VTU provider selection: ClubKonnect.

## Important work still required before production

The homepage and settings migration do not, by themselves, complete the financial and external integrations. The following must be completed and tested before production:
1. Update the active `request_withdrawal` SQL function to enforce Starter/Premium task thresholds and last-paid-plan fallback, while allowing affiliate withdrawals with no minimum. The existing transaction-PIN wrapper currently delegates to the legacy withdrawal function, so the financial validation must be added in that server-side path.
2. Update the campaign checkout and Paystack webhook/fulfilment paths so exactly 70% of verified campaign funding is reserved for task rewards and 30% is recorded as Webendy revenue, with VAT and payment processing charges calculated separately. Existing campaign checkout functions currently calculate a different platform fee and VAT model; changing only platform settings would be unsafe.
3. Update referral qualification so the commission is selected from the actual verified Starter or Premium payment, not the existing single fixed affiliate reward setting.
4. Enforce and consume the five monthly Premium featured placements in the product-feature action/RPC. The migration creates the usage ledger and plan feature flag, but the product-feature workflow still needs to call it transactionally.
5. Complete ClubKonnect API integration after merchant credentials, endpoint documentation, IP whitelist requirements and test account are supplied. No credentials are embedded in source. The homepage correctly labels VTU availability as coming soon.
6. Update Task Centre category filtering and ensure subscription entitlement checks occur server-side for new task claims. The public homepage cards are descriptive and do not make tasks available by themselves.
7. Add/verify Service Marketplace entitlements and Airtime/Data purchase, transaction history, receipt and reversal workflows.
8. Update Admin settings UI to edit these values rather than relying on SQL seed values alone.

## Deployment

Apply migration:
`supabase/migrations/20261211001000_webendy_earning_rules_and_membership_settings.sql`

Do not enable production withdrawals, campaign allocation or VTU sales based on this migration alone. Run a staging build and end-to-end tests for payment verification, wallet ledger balances, task approvals, campaign reservations and payout reversals first.
