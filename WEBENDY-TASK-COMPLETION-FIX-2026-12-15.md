# Webendy task completion fix (15 December 2026)

## Changes
- Website visit countdown now uses the task's configured `minimum_watch_seconds` (with a 3-second fallback) instead of a hardcoded 10 seconds.
- Website visit elapsed time is mirrored into the shared task watch counter so the platform progress heartbeat and completion RPC receive the same duration.
- Successful automatic completion closes the task modal immediately. The success toast remains visible.
- Platform task review detection now matches the database rules for `manual_review`, `proof_required`, and upload/recording task types.
- Platform completion SQL now respects configured website visit duration and rejects expired tasks.
- Campaign website completion SQL uses the same 3-second website visit threshold as the current website timer.

## Apply the database migration
Run `supabase/migrations/20261215000600_platform_task_duration_and_expiry_alignment.sql` in the Supabase SQL Editor.

## Important notes
- This migration does not retroactively credit or approve any existing assignment.
- The YouTube assignment created for the task that expired on 13 December 2026 remains ineligible because its task has expired. Recreate or reactivate the task through the admin interface if it should be offered again.
- Existing `in_progress` assignments should be tested by opening a currently active task and completing it through the normal UI. Do not manually set statuses or insert wallet credits.
- The source package was inspected and patched, but a full Next.js typecheck/build and live Supabase/production test were not possible in this environment because dependencies and project credentials were unavailable.
