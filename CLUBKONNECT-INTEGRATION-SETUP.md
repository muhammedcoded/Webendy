# ClubKonnect VTU integration setup

Webendy is configured to use ClubKonnect. The provider's official API documentation describes the Nellobyte REST API v1, credentials (UserID and APIKey), airtime and data purchase endpoints, and status-query endpoint.

Official references:
- https://www.clubkonnect.com/apidocs.asp
- https://www.clubkonnect.com/APIParaGetAirTimeV1
- https://www.clubkonnect.com/APIParaGetDataBundleV1

## Railway environment variables

Set these as server-side Railway variables only. Never expose them with a `NEXT_PUBLIC_` prefix.

- `CLUBKONNECT_USER_ID`: the UserID shown in your ClubKonnect account.
- `CLUBKONNECT_API_KEY`: the API key generated in your ClubKonnect account.
- `CLUBKONNECT_CALLBACK_URL`: the public HTTPS callback URL on your Webendy deployment.
- `CLUBKONNECT_API_BASE_URL`: optional, defaults to `https://www.nellobytesystems.com`.

The provider's documentation states that airtime purchases use `APIAirtimeV1.asp`, data purchases use `APIDatabundleV1.asp`, and transaction reconciliation uses `APIQueryV1.asp`. Airtime network identifiers and data product codes must be obtained from the provider's live catalogue. Do not hard-code a stale catalogue.

## Before enabling live purchases

1. Generate API credentials in ClubKonnect and whitelist the Railway outbound IP if your account requires it.
2. Confirm the live API wallet is funded and review the provider's current commission rates.
3. Run a low-value test purchase on each supported network and reconcile the order using the provider query endpoint.
4. Confirm the callback payload and failure/reversal handling with ClubKonnect support.
5. Configure a separate VTU ledger and idempotent purchase reservation/refund workflow before exposing a user-facing Buy button.

The source package deliberately does not fake successful purchases or debit a user wallet before a provider-confirmed order. API credentials and provider-side account activation are required before the VTU flow can be safely enabled.
