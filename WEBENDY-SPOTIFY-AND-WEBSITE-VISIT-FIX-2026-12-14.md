# Webendy Spotify and Website Visit task execution update

## Spotify music tasks
- The circular Play song control invokes the embedded Spotify iFrame controller, so playback remains inside Webendy.
- The listening confirmation control is hidden until Spotify playback position actually advances.
- Listening progress is accumulated from advancing Spotify playback position events. Paused, buffering, and non-advancing playback updates do not add listening time.
- The separate “I'm done listening” button appears after playback starts and remains disabled until the configured listening duration is reached (30 seconds when no duration is configured).
- The tasker must click the confirmation button. This invokes the existing server completion RPC, which checks the configured watched duration and assignment elapsed time and credits through the existing idempotent task wallet ledger flow.
- The client-side Spotify playback events are not cryptographically trusted proof of the third-party audio stream. The server validates elapsed assignment time and reported duration, but cannot independently inspect Spotify's cross-origin stream.

## Website Visit tasks
- “Do Task Now” opens the assigned destination in a new tab from a direct user click.
- The Webendy task modal starts a visible countdown using the configured visit duration, with a three-second minimum fallback.
- For automatic tasks, reaching the configured duration triggers the existing server-side completion RPC and reward verification flow.
- For creator-selected manual-review tasks, the countdown does not auto-credit. The tasker can submit for review only after the required visit duration; any configured evidence requirement remains in place.
- If the browser blocks the new tab, Webendy displays an error and does not start the visit timer.

## Verification status
- TypeScript/TSX transpile syntax check passed for `components/customer/DashboardPage.tsx` with zero syntax diagnostics.
- Full `npm run typecheck` and `npm run build` could not be completed because the extracted archive's dependency directories were incomplete and `npm ci` timed out in this environment.
- Live Spotify playback, browser popup handling, Supabase RPC execution, and wallet-ledger credit were not testable here. Test these in staging before production payouts.
- No database migration is added by this UI update. It relies on the existing `claim_platform_task`, `complete_platform_task`, and `submit_platform_task_proof` functions in the supplied project migrations.
