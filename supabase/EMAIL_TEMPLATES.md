# Webendy Supabase Auth Email Templates

Configure these in **Supabase Dashboard → Authentication → Email Templates**. The application sends staff invitations with `auth.admin.inviteUserByEmail()` and redirects accepted invitations to `/auth/callback?next=/reset-password`.

## Invite user

**Subject**

`You have been invited to join Webendy`

**HTML body**

```html
<div style="font-family:Arial,sans-serif;max-width:560px;margin:auto;padding:32px;color:#172033">
  <h1 style="margin:0 0 20px;color:#172033">Welcome to Webendy</h1>
  <p>You have been invited to join the Webendy team.</p>
  <p>To accept your invitation and create your personal password, use the secure button below.</p>
  <p style="margin:28px 0"><a href="{{ .ConfirmationURL }}" style="background:#5b42d6;color:#fff;text-decoration:none;padding:14px 22px;border-radius:8px;display:inline-block;font-weight:700">Accept invitation &amp; create password</a></p>
  <p>This link is personal to you. Do not forward it. If you were not expecting this invitation, you can ignore this email.</p>
  <p style="color:#667085;font-size:13px">Webendy Team</p>
</div>
```

Use `{{ .ConfirmationURL }}` exactly. Do not replace it with a manually constructed URL or expose a service-role key. Supabase generates and verifies the one-time invitation link.

## URL configuration

In **Authentication → URL Configuration** set:

- Site URL: `https://webendy-production.up.railway.app`
- Redirect URL allowlist: `https://webendy-production.up.railway.app/auth/callback`
- Optional local development URL: `http://localhost:3000/auth/callback`

The redirect URI must be allowed by Supabase. The app's Railway variable `NEXT_PUBLIC_APP_URL` must be `https://webendy-production.up.railway.app` with no trailing slash.

## SMTP

For reliable production delivery, configure a custom SMTP provider under **Authentication → SMTP Settings** and verify the sender domain. Supabase's default email service is rate-limited and is not intended for production-scale delivery.

## Invitation activation sequence

1. A Super Admin invites a staff email and assigns a role.
2. Supabase sends the one-time invitation email.
3. The link returns to `/auth/callback`, which establishes the Supabase session.
4. Pending staff accounts are sent to `/reset-password?invite=1`.
5. The staff member creates a password. The app then activates the pending staff profile.
6. The staff member can sign in and is routed according to their role.

No plaintext or temporary password is generated or emailed.
