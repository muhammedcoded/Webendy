# Two remaining TypeScript errors

The latest user-reported diagnostics were:
- components/backoffice/ManagementPage.tsx:34
- components/customer/DashboardPage.tsx:42

Corrections:
- Explicitly typed the audit-log row callbacks and actor lookup map in ManagementPage.
- Explicitly typed the task-row callbacks used to merge daily task lists in DashboardPage.

After replacing these files, run `npm run typecheck` again. If it passes, run `npm run build`. This package has not been verified with a full dependency-backed typecheck or Next.js build in this environment.
