'use client';
import { useEffect, useState, type FormEvent } from 'react';
import Link from 'next/link';
import { useRouter } from 'next/navigation';
import { Megaphone, Users, Store, TrendingUp, Eye, EyeOff, UserRound } from 'lucide-react';
import Logo from '@/components/Logo';
import { createClient } from '@/lib/supabase/client';

export default function SignupPage() {
  const router = useRouter();
  const [role, setRole] = useState<'tasker'|'advertiser'>('tasker');
  const [show, setShow] = useState(false); const [busy, setBusy] = useState(false);
  const [form, setForm] = useState({fullName:'',username:'',email:'',phone:'',password:'',confirmPassword:'',referralUsername:''});
  const [error, setError] = useState(''); const [success, setSuccess] = useState('');
  useEffect(() => { const params = new URLSearchParams(window.location.search); const selected = params.get('role'); if (selected === 'advertiser' || selected === 'tasker') setRole(selected); const referral = params.get('ref'); if (referral) update('referralUsername', referral); }, []);
  function update(field: keyof typeof form, value: string) { setForm(current => ({...current,[field]:value})); }

  async function submit(e: FormEvent) {
    e.preventDefault(); setError(''); setSuccess('');
    if (form.password.length < 8) { setError('Use a password with at least 8 characters.'); return; }
    if (form.password !== form.confirmPassword) { setError('Your passwords do not match.'); return; }
    if (!/^[a-zA-Z0-9_]{3,24}$/.test(form.username)) { setError('Username must be 3 to 24 characters and contain only letters, numbers or underscores.'); return; }
    setBusy(true);
    try {
      const supabase = createClient();
      const { data, error } = await supabase.auth.signUp({
        email: form.email.trim().toLowerCase(), password: form.password,
        options: {
          emailRedirectTo: `${(process.env.NEXT_PUBLIC_APP_URL || window.location.origin).replace(/\/$/, '')}/auth/callback`,
          data: { full_name: form.fullName.trim(), username: form.username.trim().toLowerCase(), phone: form.phone.trim(), role, referral_username: form.referralUsername.trim().replace(/^@/, '').toLowerCase() || null },
        },
      });
      if (error) throw error;
      if (!data.session) {
        setSuccess('Your account has been created. Check your email to verify your address before signing in.');
      } else {
        router.replace(role === 'advertiser' ? '/advertiser' : '/dashboard'); router.refresh();
      }
    } catch (err) { setError(err instanceof Error ? err.message : 'Unable to create your account.'); }
    finally { setBusy(false); }
  }

  return <main className="signup-page"><aside className="signup-aside"><Logo light/><div><h1>Join Webendy Today</h1><p>Create your account and start growing your business or earning by completing simple tasks online.</p><div className="signup-benefit"><TrendingUp/><span><b>Grow Your Reach</b><small>Run campaigns and reach active audiences.</small></span></div><div className="signup-benefit"><Users/><span><b>Earn & Grow</b><small>Complete eligible tasks and earn money.</small></span></div><div className="signup-benefit"><Store/><span><b>Your Online Shop</b><small>Showcase products in your own Webendy shop.</small></span></div></div><small>© {new Date().getFullYear()} Webendy. All rights reserved.</small></aside>
    <section className="signup-main"><div className="auth-top">Already have an account? <Link href="/login">Login</Link></div><form className="signup-card" onSubmit={submit}><div className="login-symbol"><UserRound/></div><h2>Create Your Account</h2><p className="login-subtitle">Sign up to get started with Webendy</p><label htmlFor="role">I want to join as <em>*</em></label><select id="role" value={role} onChange={e=>setRole(e.target.value as 'tasker'|'advertiser')}><option value="tasker">Tasker</option><option value="advertiser">Advertiser</option></select><div className="role-hint">{role==='tasker'?<Users size={17}/>:<Megaphone size={17}/>} {role==='tasker'?'Complete tasks, earn money and create an online shop.':'Create campaigns and promote your products, pages and websites.'}</div>
      {role==='tasker'&&<><label htmlFor="referral">Affiliate Username (Optional)</label><input id="referral" value={form.referralUsername} onChange={e=>update('referralUsername',e.target.value)} placeholder="Enter affiliate username (if any)"/></>}
      <div className="signup-fields"><div><label>Full Name <em>*</em></label><input value={form.fullName} onChange={e=>update('fullName',e.target.value)} placeholder="Enter your full name" autoComplete="name" required/></div><div><label>Username <em>*</em></label><input value={form.username} onChange={e=>update('username',e.target.value)} placeholder="Choose a username" autoComplete="username" required/></div><div><label>Email Address <em>*</em></label><input type="email" value={form.email} onChange={e=>update('email',e.target.value)} placeholder="Enter your email address" autoComplete="email" required/></div><div><label>Mobile Number <em>*</em></label><input type="tel" value={form.phone} onChange={e=>update('phone',e.target.value)} placeholder="+234 Enter mobile number" autoComplete="tel" required/></div><div><label>Password <em>*</em></label><div className="password-wrap"><input type={show?'text':'password'} value={form.password} onChange={e=>update('password',e.target.value)} placeholder="Create a password" autoComplete="new-password" required/><button type="button" onClick={()=>setShow(!show)}>{show?<EyeOff/>:<Eye/>}</button></div></div><div><label>Confirm Password <em>*</em></label><input type="password" value={form.confirmPassword} onChange={e=>update('confirmPassword',e.target.value)} placeholder="Confirm your password" autoComplete="new-password" required/></div></div>
      <label className="remember terms"><input type="checkbox" required/> I agree to the <Link href="/terms">Terms of Service</Link> and <Link href="/privacy">Privacy Policy</Link></label>
      {error&&<p className="form-message" role="alert">{error}</p>}{success&&<p className="form-message" role="status">{success}</p>}
      <button className="btn btn-primary login-submit" type="submit" disabled={busy}>{busy?'Creating account…':'Create Account'}</button><p className="signup-note">We’ll send you a confirmation email. Verify your address to activate your account.</p>
    </form></section></main>;
}
