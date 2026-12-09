'use client';
import { Suspense, useState, type FormEvent } from 'react';
import { useRouter, useSearchParams } from 'next/navigation';
import Link from 'next/link';
import { createClient } from '@/lib/supabase/client';

function ResetPasswordForm() {
  const router = useRouter();
  const searchParams = useSearchParams();
  const isInvite = searchParams.get('invite') === '1';
  const [pw, setPw] = useState('');
  const [confirm, setConfirm] = useState('');
  const [error, setError] = useState('');
  const [done, setDone] = useState(false);
  const [busy, setBusy] = useState(false);

  async function submit(e: FormEvent) {
    e.preventDefault(); setError('');
    if (pw.length < 10) { setError('Use at least 10 characters for your password.'); return; }
    if (pw !== confirm) { setError('The passwords do not match.'); return; }
    setBusy(true);
    try {
      const supabase = createClient();
      const { data: { user }, error: userError } = await supabase.auth.getUser();
      if (userError || !user) throw new Error('Your secure link has expired. Please ask the administrator to send a new invitation.');
      const { error: passwordError } = await supabase.auth.updateUser({ password: pw });
      if (passwordError) throw passwordError;
      if (isInvite || user.invited_at) {
        const response = await fetch('/api/auth/complete-staff-invitation', { method: 'POST' });
        const result = await response.json();
        if (!response.ok) throw new Error(result.error || 'Unable to activate your staff account.');
      }
      setDone(true);
      window.setTimeout(() => router.replace('/login?password-set=1'), 1300);
    } catch (err) {
      setError(err instanceof Error ? err.message : 'Unable to update password.');
    } finally { setBusy(false); }
  }

  return <main className="auth-main" style={{ minHeight: '100vh', display: 'grid', placeItems: 'center', padding: 24 }}>
    <form className="login-card" style={{ width: 'min(100%,480px)' }} onSubmit={submit}>
      <h2>{isInvite ? 'Create your Webendy staff password' : 'Set your Webendy password'}</h2>
      <p>{isInvite ? 'Your invitation is verified. Create a secure personal password to activate your staff account.' : 'Create a secure password for your Webendy account.'}</p>
      <label htmlFor="new-password">New password</label>
      <input id="new-password" type="password" autoComplete="new-password" minLength={10} value={pw} onChange={e => setPw(e.target.value)} required />
      <label htmlFor="confirm-password">Confirm new password</label>
      <input id="confirm-password" type="password" autoComplete="new-password" minLength={10} value={confirm} onChange={e => setConfirm(e.target.value)} required />
      {error && <p className="form-message" role="alert">{error}</p>}
      {done && <p className="form-message" role="status">Password saved and account activated. Redirecting to login…</p>}
      <button className="btn btn-primary login-submit" disabled={busy || done}>{busy ? 'Saving password…' : isInvite ? 'Create Password & Activate Account' : 'Update Password'}</button>
      <Link href="/login">Back to login</Link>
    </form>
  </main>;
}


export default function ResetPasswordPage() {
  return (
    <Suspense fallback={
      <main className="auth-main" style={{ minHeight: '100vh', display: 'grid', placeItems: 'center', padding: 24 }}>
        <p>Loading secure password form…</p>
      </main>
    }>
      <ResetPasswordForm />
    </Suspense>
  );
}
