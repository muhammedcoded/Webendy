# TypeScript fixes and verification

The supplied TypeScript report listed 86 diagnostics in six files:
- FinanceDepartment.tsx
- ManagementPage.tsx
- OverviewDashboard.tsx
- StaffManagementPage.tsx
- TaskReviewPage.tsx
- customer/DashboardPage.tsx

This update adds explicit row-array and Map value types in those files. Strict TypeScript settings were not weakened.

Verification performed here:
- TypeScript/TSX transpile syntax check: 57 files scanned, 0 syntax diagnostics.
- Full `tsc --noEmit` could not run because dependency installation timed out and the local runtime lacked @types/node, @types/react and @types/react-dom.
- Next.js production build was not run successfully in this environment.

Deployment workflow:
1. Replace matching files in the existing project, preserving .env.local and .git.
2. Run `npm install`.
3. Run `npm run typecheck`.
4. Run `npm run build`.
5. Only if both pass, commit and push to GitHub so Railway deploys.
6. Apply the supplied Supabase migration only if it has not already been applied.

If typecheck still reports diagnostics, share the full new output. Do not deploy until typecheck and build pass.
