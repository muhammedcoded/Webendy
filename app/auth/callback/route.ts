import { NextResponse, type NextRequest } from 'next/server';
import { createServerClient } from '@supabase/ssr';
import { roleHome } from '@/lib/auth/roles';

export async function GET(request: NextRequest) {
  const requestUrl = new URL(request.url);
  const code = requestUrl.searchParams.get('code');
  const errorCode = requestUrl.searchParams.get('error_code');
  const errorDescription = requestUrl.searchParams.get('error_description');
  const origin = (process.env.NEXT_PUBLIC_APP_URL || requestUrl.origin).replace(/\/$/, '');
  const redirect = (path: string) => NextResponse.redirect(new URL(path, origin));

  if (errorCode || errorDescription) return redirect('/login?reason=email-link');
  if (!code) return redirect('/login?reason=invalid-link');

  const cookieResponse = NextResponse.next();
  const supabase = createServerClient(
    process.env.NEXT_PUBLIC_SUPABASE_URL!,
    process.env.NEXT_PUBLIC_SUPABASE_ANON_KEY!,
    {
      cookies: {
        getAll: () => request.cookies.getAll(),
        setAll: values => values.forEach(({ name, value, options }) => cookieResponse.cookies.set(name, value, options)),
      },
    },
  );

  const { error } = await supabase.auth.exchangeCodeForSession(code);
  if (error) return redirect('/login?reason=verification-failed');

  const { data: { user } } = await supabase.auth.getUser();
  let destination = '/login?verified=1';
  if (user) {
    const { data: profile } = await supabase.from('profiles').select('primary_role,account_status').eq('id', user.id).maybeSingle();
    const staffRoles = ['finance_admin', 'manager', 'support_admin', 'task_uploader'];
    if (profile?.account_status === 'pending_verification' && staffRoles.includes(profile.primary_role || '')) {
      destination = '/reset-password?invite=1';
    } else if (profile?.account_status === 'active') {
      destination = roleHome(profile.primary_role);
    }
  }

  const finalResponse = NextResponse.redirect(new URL(destination, origin));
  cookieResponse.cookies.getAll().forEach(cookie => finalResponse.cookies.set(cookie));
  return finalResponse;
}
