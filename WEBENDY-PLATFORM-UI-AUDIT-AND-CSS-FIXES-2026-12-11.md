# Webendy platform-wide UI and CSS audit

Date: 11 December 2026

## Scope

This pass uses the supplied corrected Webendy source package. It updates the shared global stylesheet used by the public site and the Tasker, Advertiser, Backoffice, and Finance dashboards.

## Verified source findings

- `app/layout.tsx` imports `app/globals.css` at the root layout, so the dashboard styles are part of the application-wide stylesheet bundle.
- The global stylesheet contained dashboard-specific styling, but many dashboard buttons in JSX had no `className` at all. Those controls therefore relied on browser defaults unless another ancestor selector happened to style them.
- The wallet's `Add Funds` and `Withdraw Funds` actions already use the `.customer-btn` class and have authored CSS. If those exact controls still render as native browser buttons after this package is deployed, the live deployment is not serving the same updated app build or CSS bundle as this source package.
- Finance action buttons use `.fin-btn`; the `.fin-btn-light` modifier now has an explicit light-button treatment.

## Changes made

- Added a shared dashboard control baseline for buttons without classes and buttons with an empty dynamic class value in Tasker, Advertiser, and Backoffice dashboards.
- Added consistent hover, keyboard focus, disabled, icon alignment, and mobile sizing states for those controls.
- Normalized unclassed form fields, selects, and textareas in dashboard scopes, while leaving explicitly classed search fields and bespoke components under their existing component styles.
- Standardized checkbox and radio accent colours within dashboard scopes.
- Added explicit `.fin-btn-light` styling for Finance action buttons.
- Added safe responsive overflow and image/table constraints for dashboard content.

## Validation

- CSS parser validation: zero top-level or nested `@media` CSS parse errors.
- Root stylesheet import: confirmed in `app/layout.tsx`.
- Source scan: identified 43 buttons without a `className`; dashboard-scoped default styles now cover those controls. Public/login pages remain governed by their own existing styles.
- Full Next.js TypeScript/build validation could not be completed in this environment because `npm ci` timed out and left incomplete type packages (`@types/node`, `@types/react`, and `@types/react-dom`).
- No live browser session or Railway deployment credentials were available, so visual regression testing on the deployed URL and production deployment are not claimed.

## Deployment checklist

1. Replace the deployed source with the complete project in this archive. Do not upload only `globals.css` if the previous deployment is on a different source revision.
2. Preserve the live `.env` / Railway environment variables. This archive intentionally excludes secrets and generated `node_modules` / `.next` folders.
3. In a clean environment, run `npm ci`, `npm run typecheck`, and `npm run build`.
4. Deploy the resulting commit to Railway and confirm the deployment completed successfully.
5. Hard-refresh the browser or clear the site's cached assets. Verify Tasker Wallet, Tasks, Earn, My Business, Products, Market, News & Feeds, Advertiser, Backoffice Overview, News, Management, and all Finance routes at desktop and mobile widths.
6. If the wallet still shows browser-default Add Funds / Withdraw Funds buttons, inspect the deployed page's loaded CSS asset and confirm it contains `.customer-btn` and the new dashboard control normalization block. That indicates a stale/mismatched deployment or cached asset, not a missing wallet button rule in this source.
