# Webendy update: 14 December 2026

## Public pages and responsive UI
- Removed the long Task Wallet minimum and referral commission paragraph from the tasker access modal so the content is shorter and easier to scroll.
- Removed the Payment verification and Separate financial records explainer cards from the public pricing information page.
- Marketplace and Services in the public top navigation now open their dedicated public routes.
- The public homepage now includes a Webendy Editorial feed showing up to three published stories with a thumbnail, category, title, excerpt and Read Now link, plus a link to all news.
- Added responsive editorial card styling and tighter mobile modal sizing/scroll behavior.

## Task creation and completion
- Music task creation now validates a Spotify track URL and a positive listening duration, and saves the Spotify track URI in task configuration.
- The task creation success message now states that eligible subscribed Taskers can see the published task in Earn & Rewards rather than describing daily allocations.
- Spotify music tasks now use Spotify's iFrame API inside the task modal. The Play Music button starts playback in the embedded player, without opening a new tab.
- Music progress counts only when the embedded Spotify playback position advances while playback is active and not buffering. Once the configured duration is reached, Webendy calls the existing server-side completion RPC automatically.
- Removed the manual "I have finished listening" action. On confirmed credit, the task modal is replaced by the reward confirmation, and the existing reward sound is played.
- Completed assignments remain in the Tasker's task history and display as Already Done, with a tooltip explaining that the task cannot be repeated.
- The client subscription expiry check now accepts active subscriptions with no end date.

## Important limitations and deployment checks
- Spotify controls and playback events are provided by Spotify's official Embed iFrame API. Spotify documents that the Play method may not work in every browser/user context. The task therefore waits for actual playback progress and does not credit on a timer alone. Spotify may require the member to sign in or satisfy Spotify playback restrictions.
- Spotify playback verification occurs in the browser. The server still performs the existing assignment status, minimum elapsed-time, slot-limit and idempotent wallet-credit checks. It cannot independently verify the third-party audio stream itself.
- Tasks requiring manual review still await admin approval. Their reward is credited by the existing review RPC after approval.
- A full Next.js build and live Supabase/Spotify end-to-end test were not possible in this environment. Apply no database migration for these UI changes, but test task creation, claim, playback, reward ledger and repeat-task prevention in staging before production deployment.
