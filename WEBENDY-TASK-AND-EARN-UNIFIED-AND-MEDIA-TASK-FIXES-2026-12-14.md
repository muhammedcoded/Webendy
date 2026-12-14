# Webendy Task & Earn unified workspace and media task fixes

## Task & Earn navigation
- Combined the legacy Earn and Tasks routes into one Task & Earn workspace.
- Replaced the separate Earn and Tasks sidebar entries with one Task & Earn item.
- Updated the mobile bottom navigation to use the same single entry.
- Kept `/dashboard/earn` backward-compatible by redirecting it to `/dashboard/tasks`.
- Combined available, in-progress, under-review, completed and failed task states into one tabbed page.
- Added four compact summary cards for Task Wallet, available tasks, in-progress tasks and completed tasks.
- Combined category, platform, reward and sort filters in the unified page.

## YouTube playback tasks
- Replaced the plain YouTube iframe with the YouTube IFrame Player API.
- The watched-time counter starts only after YouTube reports the player is actively playing.
- The counter advances only when the playback position moves forward, and pauses counting when playback pauses or buffers.
- Once the configured watch duration is reached, Webendy automatically calls the existing completion RPC.
- Removed the manual "I have finished watching" button for YouTube video tasks.
- Added an early-close guard with a small instruction message until the required watch duration has been reached.
- Added an embed-error message for videos that cannot be embedded.

## Spotify and audio playback tasks
- Spotify player readiness is now set from the iFrame API controller creation callback, rather than waiting for a separate `ready` event that may not fire.
- The Play Music button remains inside Webendy and calls the embedded Spotify controller.
- Listening time counts only while Spotify playback is active, not paused or buffering, and the track position advances.
- The configured listening duration triggers automatic completion and the existing wallet credit RPC.
- Added an elapsed listening counter to the music task status.
- Direct audio-file tasks now count actual advancing playback time and automatically complete at the configured duration.

## Completion and wallet handling
- The existing server-side `complete_platform_task` RPC remains the authority for platform-task crediting, assignment-state checks, slot checks, minimum elapsed time and idempotent wallet ledger credit.
- Client media handlers call the RPC only after the configured media progress threshold is reached.
- If the completion request fails, the client unlocks its completion guard so the tasker can retry instead of becoming stuck.
- Successful completion refreshes account data, switches to Completed, displays the existing reward confirmation and plays the reward sound.
- Manual-review and proof-upload tasks remain pending until staff approval. They are not automatically credited before review.

## Verification and limitations
- Modified TSX files were parsed with the installed TypeScript compiler's transpile parser. No syntax diagnostics were reported.
- ZIP integrity was checked after packaging.
- A full Next.js build was not run because this source copy does not include `node_modules`.
- Live YouTube, Spotify, Supabase RPC and wallet-ledger end-to-end tests were not available in this environment. Browser playback availability still depends on the third-party provider, account state, embed permissions and browser restrictions.
- No database migration is introduced by this change. The existing `complete_platform_task` function must already be deployed in Supabase.
