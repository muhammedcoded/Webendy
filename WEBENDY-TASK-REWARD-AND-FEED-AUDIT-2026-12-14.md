# Webendy Task Reward and Task Feed Audit

## Source review findings

- Automatic platform-task rewards use `complete_platform_task`, which credits the Task Wallet through `credit_wallet` with an assignment-specific idempotency key. The wallet credit is therefore designed to happen once per assignment.
- The prior completion function only checked elapsed time since assignment creation. It did not require the playback counter to reach the configured watch/listen duration. This could allow early completion after waiting, even without actual playback.
- YouTube and Spotify playback counters are driven by player playback events in the browser. The browser calls the completion RPC when the counter reaches the configured duration.
- Manual-review tasks are submitted through `submit_platform_task_proof`; their rewards are credited by the staff approval function, not at submission time.
- Campaign task rewards follow a separate workflow and are credited by the campaign approval RPC after review.
- The Tasker feed previously queried the RPC first and queried `platform_tasks` directly only when the RPC result was empty. This could omit tasks present in the direct table but missing from a partial RPC result.
- Platform tasks created by the uploader were being assigned a hard-coded 24-hour expiry, which could make them disappear even when the uploader did not intend an expiry.

## Changes in this update

1. The Tasker feed now merges the RPC feed with a direct active-task query, deduplicating by task ID and preserving subscription-tier, expiry and remaining-slot filtering.
2. New platform tasks created by the Super Admin or Task Uploader no longer receive an automatic 24-hour expiry. The task list displays `No expiry set` when appropriate.
3. The completion RPC now requires the submitted playback/listening counter to meet the task's configured minimum duration, in addition to checking elapsed time since assignment.
4. The browser passes the actual accumulated YouTube, Spotify iframe or local audio playback counter to the completion RPC. The website visit flow passes its configured wait duration.
5. Existing assignment-specific wallet credit idempotency is retained.

## Important limitations

- Browser playback counters are client-reported. The database now checks the supplied duration, but it cannot independently prove that a human listened to or watched the media. A production-grade anti-fraud design needs server-recorded playback sessions/heartbeats and provider-supported playback verification where available.
- Spotify embeds and YouTube embeds can be blocked by browser settings, content restrictions, privacy settings or provider policies. The app can count playback events only when the embed reports them.
- Supabase migrations must be applied before the new RPC signature is available in production.
- Live database, Paystack and Railway tests were not possible in this offline source audit.
