# Webendy: Admin user profile editing and password reset

## What this update adds
- Super Admin-only API to edit selected profile fields for an existing user.
- User Management table actions: Edit profile and Send password reset.
- Password reset sends a Supabase recovery email to the user's registered email. An administrator cannot view or read the user's existing password.
- Profile changes and password-reset requests are written to `audit_logs`.

## Editable profile fields
Full name, username, phone, date of birth, gender, country, state, city and language.

Email, account role, account status and password are not directly editable in the profile form. Use existing role/account controls for access changes. Use Send password reset to let the account holder choose a new password.

## Installation
1. Download and extract this ZIP.
2. Copy the contents of `Webendy-main` over your current Webendy repository, preserving your existing `.env` and any local-only files. Do not replace your Railway secrets with values from this package.
3. Commit and push the changed files to your GitHub repository, then wait for Railway to deploy.
4. No new Supabase SQL migration is required for these changes.
5. In Supabase Authentication > URL Configuration, ensure Site URL is `https://webendy-production.up.railway.app` and add `https://webendy-production.up.railway.app/auth/callback` to Redirect URLs.
6. Configure SMTP and the Password Recovery email template in Supabase if you want branded/reliable recovery email delivery. The recovery template must use Supabase's `{{ .ConfirmationURL }}` and the allowed callback must include `/auth/callback`.
7. Sign in as the active Super Admin. Open Backoffice > User Management. Each user row has Edit profile and Send password reset actions.

## Required Railway variables
The existing project must have:
- `NEXT_PUBLIC_APP_URL=https://webendy-production.up.railway.app`
- `NEXT_PUBLIC_SUPABASE_URL`
- `NEXT_PUBLIC_SUPABASE_ANON_KEY`
- `SUPABASE_SERVICE_ROLE_KEY`

Keep `SUPABASE_SERVICE_ROLE_KEY` server-side only. Never add it to a `NEXT_PUBLIC_` variable.

## Validation note
This source update was created from the supplied Webendy source ZIP. Dependency installation was interrupted in the execution environment, so a full `npm run typecheck` and `npm run build` could not be completed here. Run both checks in your development environment before production deployment.
