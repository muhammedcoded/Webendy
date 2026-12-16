# Webendy task completion repair (16 Dec 2026)

## Source used
This repair is based on the uploaded `Webendy-task-system-a-to-z-repair-2026-12-15.zip` project.

## Changes

1. Added `supabase/migrations/20261216000100_final_task_completion_duration_alignment.sql`.
   - Replaces the final platform and campaign completion RPCs together.
   - Uses task-configured `wait_seconds` as the first duration source for website visits.
   - Safely parses numeric duration settings so malformed text does not cause an integer-cast failure.
   - Keeps reward credit, earnings row creation, and assignment completion inside the same database transaction.
   - Preserves the existing idempotency key and ledger reference flow.
2. Updated `components/customer/DashboardPage.tsx`.
   - Uses the same configured website duration precedence in the UI countdown and completion button.
   - Displays the actual Supabase completion error inside the open task dialog, rather than relying only on a short-lived toast.
   - Clears the task error when the dialog is closed or another completion attempt begins.

## Required deployment
Apply the new migration after all existing migrations. Then deploy the updated application code. Do not apply the migration to a different project/environment than the app uses.

## Verification limits
- `npm ci` timed out in this environment.
- `tsc --noEmit` could not run because React and Node type definitions were not installed.
- No live Supabase database was connected, so migration execution and real reward credits are not certified here.
- Browser tests for website, YouTube, Spotify, TikTok, and campaign tasks remain necessary.

## Important
This repair makes the configured website duration consistent and exposes the actual database rejection reason. It does not credit old incomplete assignments automatically. Those must be reviewed individually to avoid paying for uncompleted tasks or paying twice.
