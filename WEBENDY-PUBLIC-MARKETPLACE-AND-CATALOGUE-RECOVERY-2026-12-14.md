# Webendy public catalogue recovery and marketplace update

## Frontend changes
- The public homepage feed now loads tasks, businesses, products, services, provider details and editorial independently. A failure in one public feed no longer clears all other sections or blocks the page with a global listings error.
- The public Marketplace page focuses on products. The separate store directory has been removed.
- Each product shows a compact "Sold by [business]" link. Selecting the seller opens the shop details and its product catalogue.
- Marketplace product categories are available through a selector alongside product search and pagination.
- Removed the Supabase authentication and email-verification note from the registration form. Authentication and email verification behavior itself is unchanged.

## Database migration
Apply `supabase/migrations/20261214000300_public_catalogue_permissions_and_schema_safety.sql` in Supabase SQL Editor. It ensures the public catalogue columns exist and grants anonymous read access only to published businesses, products, services, verified provider profiles and published editorial content.

The service image gallery migration `20261214000250_service_listing_multiple_images.sql` must also be applied if it has not already been applied.

## Task earning review
- Admin task creation currently inserts directly into `public.platform_tasks`, validates required destination URLs, positive rewards, positive task quantity, and a Spotify track URL plus non-zero listening duration for Music Task.
- Task claims are handled by `claim_platform_task`, which checks active subscription, Premium eligibility, task availability and the five accepted-task daily limit.
- Automatic platform task completion calls `complete_platform_task`, which locks the assignment, checks status, checks the task duration and remaining quantity, and credits the Task Wallet through the idempotent wallet-credit workflow.
- Manual-review/upload tasks use `submit_platform_task_proof` and require staff approval.
- Spotify playback progress is measured in the embedded Spotify player on the client. The server completion function checks assignment elapsed time, not Spotify playback telemetry. Therefore, Spotify playback integrity cannot be guaranteed against a modified client without a trusted playback verification integration. Test actual Spotify playback and wallet credit in staging before production payouts.

## Deployment status
No Railway deployment or live Supabase migration was performed by this source update.
