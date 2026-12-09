'use client';
import { useState, type FormEvent } from 'react';
import Link from 'next/link';
import { useRouter } from 'next/navigation';
import { Eye, EyeOff, ClipboardCheck, ShoppingBag, Users, ShieldCheck, LockKeyhole, Zap, Wallet, ArrowRight } from 'lucide-react';
import Logo from '@/components/Logo';
import { createClient } from '@/lib/supabase/client';
import { roleHome } from '@/lib/auth/roles';

export default function LoginPage() {
  const router = useRouter();
  const [show, setShow] = useState(false);
  const [email, setEmail] = useState('');
  const [password, setPassword] = useState('');
  const [message, setMessage] = useState('');
  const [busy, setBusy] = useState(false);
  const [loginSuccess, setLoginSuccess] = useState(false);

  async function submit(e: FormEvent) {
    e.preventDefault(); setMessage(''); setBusy(true);
    try {
      const supabase = createClient();
      const { error } = await supabase.auth.signInWithPassword({ email: email.trim().toLowerCase(), password });
      if (error) throw error;
      const { data: { user } } = await supabase.auth.getUser();
      const { data: profile } = await supabase.from('profiles').select('primary_role').eq('id', user?.id).maybeSingle();
      const role = profile?.primary_role || user?.user_metadata?.role || 'tasker';
      const next = new URLSearchParams(window.location.search).get('next');
      router.replace(next && next.startsWith('/') && !next.startsWith('//') ? next : roleHome(role));
      router.refresh();
    } catch (error) {
      setMessage(error instanceof Error ? error.message : 'Unable to sign in. Please try again.');
    } finally { setBusy(false); }
  }

  async function googleSignIn() {
    setMessage('');
    try {
      const supabase = createClient();
      const { error } = await supabase.auth.signInWithOAuth({
        provider: 'google',
        options: { redirectTo: `${(process.env.NEXT_PUBLIC_APP_URL || window.location.origin).replace(/\/$/, '')}/auth/callback` },
      });
      if (error) throw error;
    } catch (error) { setMessage(error instanceof Error ? error.message : 'Google sign-in is unavailable.'); }
  }

  return <main className="auth-page"><aside className="auth-aside"><Logo light/><div className="auth-aside-content"><span className="eyebrow eyebrow-light">Welcome back</span><h1>Welcome Back!<br/>Glad to see you again.</h1><p>Login to your Webendy account and continue earning, selling and growing your online business.</p><div className="auth-points"><div><ClipboardCheck/><span><b>Do Tasks & Earn</b><small>Complete tasks from advertisers and earn money.</small></span></div><div><ShoppingBag/><span><b>Run Your Online Shop</b><small>Get your own online shop space and showcase products.</small></span></div><div><Users/><span><b>Affiliate Earnings</b><small>Invite others and earn referral commissions.</small></span></div><div><ShieldCheck/><span><b>Secure & Trusted</b><small>Your account and payments are protected.</small></span></div></div><div className="auth-art"><div className="auth-lock"><LockKeyhole size={54}/></div><div className="auth-laptop"><span>W</span></div><div className="auth-coins">₦</div></div></div><small className="auth-copyright">© {new Date().getFullYear()} Webendy. All rights reserved.</small></aside>
    <section className="auth-main"><div className="auth-top">Don't have an account? <Link href="/signup">Create Account</Link></div><div className="login-card"><div className="login-symbol"><LockKeyhole/></div><h2>Welcome Back</h2><p className="login-subtitle">Login to your Webendy account</p><form onSubmit={submit}><label htmlFor="identity">Email Address</label><input id="identity" type="email" autoComplete="username" placeholder="Enter your email address" value={email} onChange={e=>setEmail(e.target.value)} required/><label htmlFor="password">Password</label><div className="password-wrap"><input id="password" type={show?'text':'password'} autoComplete="current-password" placeholder="Enter your password" value={password} onChange={e=>setPassword(e.target.value)} required/><button type="button" onClick={()=>setShow(!show)} aria-label={show?'Hide password':'Show password'}>{show?<EyeOff/>:<Eye/>}</button></div><div className="form-options"><label className="remember"><input type="checkbox" defaultChecked/> Remember me</label><Link href="/forgot-password">Forgot Password?</Link></div><button className="btn btn-primary login-submit" type="submit" disabled={busy}>{busy?'Signing in…':'Login to Account'} <ArrowRight size={17}/></button>{message&&<p className="form-message" role="alert">{message}</p>}</form><div className="or-divider"><span>or continue with</span></div><div className="social-login"><button type="button" onClick={googleSignIn}><b className="google-g">G</b> Continue with Google</button></div><p className="signup-prompt">Don't have an account? <Link href="/signup">Create Account</Link></p></div><div className="trust-row"><div><ShieldCheck/><span><b>Secure Payments</b><small>Powered by Paystack</small></span></div><div><Zap/><span><b>Instant Access</b><small>Get started right away</small></span></div><div><Wallet/><span><b>Withdraw Earnings</b><small>Manage your earnings</small></span></div><div><Users/><span><b>One Platform</b><small>Taskers and advertisers</small></span></div></div></section>{loginSuccess&&<div className="webendy-success-overlay"><div className="webendy-success-card"><span className="webendy-success-icon">✓</span><h2>Login successful</h2><p>Welcome back to Webendy. Opening your workspace…</p></div></div>}</main>;
}
