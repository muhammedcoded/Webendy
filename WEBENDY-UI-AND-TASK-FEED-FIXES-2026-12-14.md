# Webendy UI and task feed fixes | 14 December 2026

## Changes in this update
- Shortened the public Marketplace hero heading and supporting copy. Added subtle translucent shopping, phone, store and parcel artwork over the purple hero background.
- Added a searchable category drawer for the public Marketplace on mobile while retaining the desktop category sidebar.
- Reduced the Services hero height and copy, and added a searchable mobile service-category drawer while retaining desktop categories.
- Removed the Preview badge from the public Available Tasks panel.
- Renamed the Tasker dashboard Business navigation item to Marketplace in the desktop sidebar and mobile navigation.
- Renamed the Backoffice Tasks & Earnings navigation item and page heading to Create Tasks. Removed the Task Catalogue & Rewards tab from the visible task uploader navigation.
- Added a fallback task feed query for eligible subscribed Taskers when the get_my_daily_platform_tasks RPC returns no rows or errors. The fallback reads active platform tasks, excludes expired or exhausted tasks, respects Premium-only eligibility, and avoids showing tasks already assigned to the Tasker.

## Validation
- TypeScript TSX syntax transpilation passed for all seven modified TSX files.
- A complete Next.js build was not run because dependency installation did not complete in this environment.
- The task feed still requires validation against the live Supabase project and a real active Starter/Premium account. No live database migration was applied by this package.
