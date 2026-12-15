# Webendy task, marketplace and reward corrections (2026-12-15)

## Changes made
- Website Visit now uses a 10-second timer in the task popup and presents an explicit completion button after the timer. It no longer attempts to auto-submit when the countdown reaches zero.
- The Website Visit completion button submits to the platform completion RPC, or submits for review when manual review is enabled.
- Added a database migration overriding `complete_platform_task` so Website Visit tasks require 10 seconds server-side while other task types retain their configured duration. The function returns the idempotent wallet ledger ID and checks for an existing reward on repeat calls.
- Spotify helper text requested for removal has been removed.
- Spotify completion button remains visible after the listening countdown and requires the user to click it.
- TikTok embed changed from `/embed/v2/` to TikTok's dedicated `/player/v1/` iframe endpoint with player controls enabled.
- YouTube remains embedded through the IFrame API and counts active playback only.
- Task popup close button now closes the popup at any time. Closing does not complete or credit the task.
- Public homepage product cards now force product information into a separate white section below the product image, preventing legacy overlay styling.
- Public product image button now has an explicit button type and accessible label.

## Verification
- TypeScript/TSX syntax transpilation: passed for 103 source files with zero syntax diagnostics.
- ZIP integrity: checked after packaging.
- Full `npm run typecheck` and production build: not verified because dependency type packages are incomplete in this environment.
- Live TikTok/Spotify/YouTube playback, Supabase RPC execution, and actual Task Wallet credit: not verified against a live/staging database.
- SQL migration is included but has NOT been applied to Supabase.

## Important platform limitations
- TikTok iframe playback can still be restricted by TikTok, browser privacy settings, region, cookies, or video embed permissions. The Player endpoint improves the embed configuration but cannot guarantee every TikTok video is embeddable.
- Website Visit timer confirms elapsed time after opening the destination tab. It cannot prove active browsing.
- Browser playback events for Spotify and YouTube are not cryptographic proof of human listening or viewing.
