# Super Admin manual password change

The User Management edit-profile dialog now includes a **Manually change password** section.

## Behaviour
- Only an authenticated, active Super Admin can call the endpoint.
- The admin enters and confirms a new password (minimum 10 characters).
- The server uses Supabase Auth Admin `updateUserById` with the service-role client.
- The password is never returned to the browser after submission and is not written to audit logs.
- An audit event records that the password was manually changed, without recording the password.
- The admin must communicate the new password to the user through a separate secure channel. The user can change it again after signing in.

## Required configuration
No SQL migration or new Railway variable is required. The existing `SUPABASE_SERVICE_ROLE_KEY` must be configured in Railway and must remain server-only. The feature will fail if the service-role key is missing or invalid.

## Where to use it
Backoffice → User Management → select a user → Edit profile → Manually change password → enter and confirm the password → Set user password.

The existing **Send password reset** action remains available. Use that when you prefer the user to choose their own password through a secure email link.
