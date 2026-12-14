# Webendy Homepage Three-Column UI Update

Implemented the approved public homepage arrangement:

- Removed the All / Tasks / Products / Businesses / Services filter-chip row between the hero and content.
- Moved the hero to span the full content width.
- Replaced the prior centre-plus-advertising-sidebar layout with three columns: Available Tasks, Marketplace, and Services.
- Removed the large advertiser and tasker promotional cards and the compact promotional tile block from the homepage right rail.
- Added a separate task search field and a vertically scrollable task preview list.
- Added Marketplace category filtering, product search, six products per page, seller attribution (`By [Business Name]`), and pagination.
- Added Services category filtering, service search, provider attribution, and pagination.
- Added pagination to the dedicated Marketplace and Services pages while retaining their search and category controls.
- Increased homepage public listing fetch limits so pagination has more than one page of data to display.
- Made the guest sidebar navigation independently scrollable on desktop and laptop layouts.
- Added a new Supabase migration to remove the previous 100-task cap from the public active-task preview RPC. Apply `supabase/migrations/20261214000100_public_homepage_all_active_tasks.sql` to the connected Supabase project.

Guest task previews remain non-interactive for earning. Clicking a task prompts login/signup. Authenticated task acceptance must continue to enforce active subscription and audience eligibility on the server.

## Validation

- Reviewed changed TSX files with the globally available TypeScript parser/compiler. No diagnostics were reported for the three changed public page components.
- Full project typecheck/build was not possible in this environment because dependencies were not installed. `npm ci` did not complete within the available execution window.
- The new SQL migration has not been applied to Supabase.
- No Railway deployment was performed.
