import { NextResponse, type NextRequest } from 'next/server';
import { createServerClient } from '@supabase/ssr';
import { roleHome } from '@/lib/auth/roles';

export async function GET(request: NextRequest) {
  const requestUrl = new URL(request.url);
  const code = requestUrl.searchParams.get('code');
  const next = requestUrl.searchParams.get('next');
  const errorCode = requestUrl.searchParams.get('error_code');
  const errorDescription = requestUrl.searchParams.get('error_description');
  const origin = (process.env.NEXT_PUBLIC_APP_URL || requestUrl.origin).replace(/\/$/, '');

  if (errorCode || errorDescription) {
    const failed = new URL('/login', origin);
    failed.searchParams.set('reason', 'email-link');
    return NextResponse.redirect(failed);
  }

  if (!code) return NextResponse.redirect(new URL('/login?reason=invalid-link', origin));

  const response = NextResponse.redirect(new URL('/dashboard', origin));
  const supabase = createServerClient(
    process.env.NEXT_PUBLIC_SUPABASE_URL!,
    process.env.NEXT_PUBLIC_SUPABASE_ANON_KEY!,
    {
      cookies: {
        getAll: () => request.cookies.getAll(),
        setAll: values => values.forEach(({ name, value, options }) => response.cookies.set(name, value, options)),
      },
    },
  );

  const { error: exchangeError } = await supabase.auth.exchangeCodeForSession(code);
  if (exchangeError) {
    const failed = new URL('/login', origin);
    failed.searchParams.set('reason', 'verification-failed');
    return NextResponse.redirect(failed);
  }

  const { data: { user } } = await supabase.auth.getUser();
  if (next === '/reset-password' || user?.invited_at) return NextResponse.redirect(new URL('/reset-password?invite=1', origin), { headers: response.headers });
  if (user) {
    const { data: profile } = await supabase.from('profiles').select('primary_role,account_status').eq('id', user.id).maybeSingle();
    if (profile?.account_status === 'active') return NextResponse.redirect(new URL(roleHome(profile.primary_role), origin), { headers: response.headers });
  }
  return NextResponse.redirect(new URL('/login?verified=1', origin), { headers: response.headers });
}
