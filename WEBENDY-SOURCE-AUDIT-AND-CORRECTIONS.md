# Webendy source audit and corrections

## Changes in this revision
- Website Visit countdown now defaults to 30 seconds when no duration is configured. An explicit task duration is still respected.
- Website Visit manual-review button wording now clearly submits the visit for review.
- Failed task cards no longer offer Retry Task, because the database enforces one assignment per task per member. The card now shows Failed, matching the one-time task rule.
- Failed completion attempts release the Spotify, YouTube, and Website Visit in-flight credit guards so the UI is not permanently locked.

## Verification
- ZIP integrity: passed.
- TypeScript/TSX syntax transpilation: passed for 103 source files, zero syntax diagnostics.
- Full `npm run typecheck`: blocked because installed dependencies are incomplete. TypeScript reports missing type definition packages for `node`, `react`, and `react-dom`.
- Next.js production build: not verified.
- Live Spotify playback, external Website Visit behaviour, Supabase RPC execution, and actual wallet credit: not verified in a live/staging environment.

## Known limitations
- Website Visit timing verifies elapsed time after the destination tab opens. It cannot prove that the user actively browsed the destination.
- Spotify playback events originate from the embedded player in the browser. They are not cryptographic proof of human listening.
- Some backoffice screens still use native browser confirmation or prompt dialogs and require a separate UI pass.
