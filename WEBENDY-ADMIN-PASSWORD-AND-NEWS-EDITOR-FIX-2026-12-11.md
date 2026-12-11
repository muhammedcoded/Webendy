# Webendy admin password and editorial editor fixes

## Admin user management
- Added a manual password change section inside the Super Admin Edit User modal.
- Super Admin enters a new password and confirms it. Minimum length is 10 characters.
- A confirmation prompt appears before the password is changed.
- The new API endpoint is `PUT /api/backoffice/users/[id]/password`.
- The endpoint independently verifies the signed-in user is an active Super Admin, uses the Supabase service-role admin API to set the password, blocks changing the current Super Admin's own password through this screen, and writes an audit log event without storing the password.
- The existing email-based Reset password action remains available.

## News & Feeds editor
- Added an X close control to the editor header.
- Added a separate Save as draft action beside Create article / Save changes.
- Drafts can be saved with a title and slug before the article body is complete. Publishing still requires article content.
- Added rich-text and plain-text editing modes so content can be entered even if the rich-text surface has a browser/editor issue.
- Improved contentEditable focus, keyboard focus, paste handling and selection preservation when using the formatting toolbar.
- Added clearer slug-conflict and database-save error messages.
- Draft status is persisted as `draft`; publishing sets `published_at`.

## Files changed
- `components/backoffice/ManagementPage.tsx`
- `components/backoffice/NewsManagementPage.tsx`
- `app/api/backoffice/users/[id]/password/route.ts`
- `app/globals.css`

## Security notes
- Manual password setting is available only to an active Super Admin.
- Password is sent only over the authenticated same-origin API request and is not written to audit logs.
- The password is not returned to the browser after the update.
- The current Super Admin account cannot be modified through this user-management action.

## Validation
- Source-level checks confirm the new endpoint and UI controls are present.
- Full Next.js build and live Supabase checks still need to be run in the deployment environment.
