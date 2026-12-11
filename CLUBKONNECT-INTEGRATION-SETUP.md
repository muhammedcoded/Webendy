# Webendy ClubKonnect VTU integration

The application now includes server-side ClubKonnect airtime and data purchase workflows. The integration uses the legacy Nellobyte REST-over-HTTPS endpoints because the existing Railway configuration uses the `CLUBKONNECT_USER_ID` and `CLUBKONNECT_API_KEY` credentials.

## Railway variables already configured by the project owner

- `CLUBKONNECT_USER_ID`
- `CLUBKONNECT_API_KEY`
- `CLUBKONNECT_CALLBACK_URL` (recommended: `https://YOUR-WEBENDY-DOMAIN/api/vtu/callback`)
- `CLUBKONNECT_API_BASE_URL` (optional, defaults to `https://www.nellobytesystems.com`)

Do not add a `NEXT_PUBLIC_` prefix to credentials. They must remain server-side.

## Endpoints used

- Airtime catalogue: `APIAirtimeNetworkV2.asp`
- Data network catalogue: `APIDatabundleNetworkV2.asp`
- Data plan catalogue: `APIDatabundlePlansV2.asp`
- Airtime purchase: `APIAirtimeV1.asp`
- Data purchase: `APIDatabundleV1.asp`
- Transaction query: `APIQueryV1.asp`

Provider documentation: https://www.clubkonnect.com/apidocs.asp

## Database migrations

Apply these migrations in order if they have not already been applied:

1. `20261211001100_webendy_financial_rules_and_premium_features.sql`
2. `20261211001200_vtu_airtime_data.sql`
3. `20261211001300_service_marketplace.sql`

The VTU settings default to disabled. After applying migration 012, sign in as Super Admin, open Backoffice > Airtime & Data Settings, verify the credential status and supported networks, set a markup if needed, then enable purchases. The Tasker page is `/dashboard/airtime-data`.

## Purchase and wallet handling

- A Tasker must have an active account and sufficient Task Wallet balance.
- The server validates the phone number, service, network and current data-plan price.
- The wallet amount is reserved atomically and a unique request reference is created before calling ClubKonnect.
- A confirmed successful provider response leaves the reserved debit in place because the service was delivered.
- A confirmed provider failure refunds the Task Wallet through an idempotent ledger entry.
- If the provider request times out or the outcome is uncertain, the order remains pending. It is not refunded until provider status is confirmed, preventing a free top-up after an ambiguous timeout.
- ClubKonnect callbacks query the provider before applying a final status.
- The scheduled reconciliation endpoint is `/api/cron/vtu-reconcile` and requires `Authorization: Bearer <CRON_SECRET>`. Configure a Railway Cron service to call it periodically, for example every 5 minutes, to reconcile pending requests if a callback is delayed.

## Live verification still required

The code has not been able to make a live authenticated call from this environment. Before enabling purchases for Taskers, verify the live catalogue, a low-value airtime purchase, a low-value data purchase, callback delivery, a provider failure/refund, and the scheduled reconciliation request against the configured ClubKonnect account. Check the provider account's IP whitelist if requests are rejected.
