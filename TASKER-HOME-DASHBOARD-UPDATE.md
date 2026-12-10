# Webendy Tasker Home Dashboard Update

## What's changed
- Rebuilt the Tasker home screen around the supplied reference: welcome and earnings banner, today's task list, marketplace product cards, and quick actions.
- Shows the tasker's first name, task wallet, affiliate wallet, affiliate username, and a Withdraw action.
- The home page's Available Tasks panel is specifically for tasks published on the current local calendar day. Older active tasks remain available from the full Tasks page.
- Adds the original task publication date to task cards, including task cards on the full Tasks page.
- Marketplace cards load published products and their published business names from Supabase. Product images use the first saved image URL when present.
- Responsive layout for tablet and mobile widths.

## Supabase migration required
Run `supabase/migrations/20261210000100_available_tasks_created_at.sql` once in Supabase SQL Editor. This updates `get_available_campaign_tasks()` to return each task's original `created_at` timestamp, which is required for the home page's daily filter and task date labels.

Do not rerun the migration if it has already completed successfully.

## Local checks
Run:

```powershell
npm run typecheck
npm run build
```

The source package was not able to complete a full typecheck/build in the preparation environment because this baseline has existing TypeScript errors in other components and the Next.js SWC binary could not be downloaded in the offline environment. The changed Tasker dashboard file introduced no additional TypeScript diagnostics in the check output.
