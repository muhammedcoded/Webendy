import { createServerClient } from '@supabase/ssr';
import { NextResponse, type NextRequest } from 'next/server';
import type { AppRole } from '@/lib/auth/roles';

const roleHome = (role: string | null | undefined) => {
  if (role === 'advertiser') return '/advertiser';
  if (role === 'finance_admin') return '/backoffice/finance';
  if (role === 'task_uploader') return '/backoffice/tasks';
  if (['super_admin', 'manager', 'support_admin'].includes(role || '')) return '/backoffice';
  return '/dashboard';
};

export async function middleware(request: NextRequest) {
  let response = NextResponse.next({ request });
  const url = process.env.NEXT_PUBLIC_SUPABASE_URL;
  const key = process.env.NEXT_PUBLIC_SUPABASE_ANON_KEY;
  const path = request.nextUrl.pathname;
  const protectedPath = path.startsWith('/dashboard') || path.startsWith('/advertiser') || path.startsWith('/backoffice');
  const loginPath = path === '/login' || path === '/advertiser/login' || path === '/backoffice/login';

  // Public pages remain available before Supabase is configured, but protected areas fail closed.
  if (!url || !key) {
    if (protectedPath && !loginPath) {
      const target = new URL('/login', request.url);
      target.searchParams.set('reason', 'configuration');
      return NextResponse.redirect(target);
    }
    return response;
  }

  const supabase = createServerClient(url, key, {
    cookies: {
      getAll: () => request.cookies.getAll(),
      setAll(cookiesToSet) {
        cookiesToSet.forEach(({ name, value }) => request.cookies.set(name, value));
        response = NextResponse.next({ request });
        cookiesToSet.forEach(({ name, value, options }) => response.cookies.set(name, value, options));
      },
    },
  });

  const { data: { user } } = await supabase.auth.getUser();
  if (!user) {
    if (!protectedPath || loginPath) return response;
    const target = new URL(path.startsWith('/backoffice') ? '/backoffice/login' : '/login', request.url);
    target.searchParams.set('next', path);
    return NextResponse.redirect(target);
  }

  const { data: profile } = await supabase
    .from('profiles')
    .select('primary_role, account_status')
    .eq('id', user.id)
    .maybeSingle();

  const role = (profile?.primary_role || user.user_metadata?.role || 'tasker') as AppRole;
  const active = profile?.account_status ? profile.account_status === 'active' : true;
  if (!active) {
    await supabase.auth.signOut();
    return NextResponse.redirect(new URL('/login?reason=account-disabled', request.url));
  }

  // Once a user has enrolled a verified TOTP factor, require AAL2 for every
  // dashboard and Backoffice route, not just for the enrollment screen.
  if (path.startsWith('/dashboard') || path.startsWith('/backoffice')) {
    const { data: assurance } = await supabase.auth.mfa.getAuthenticatorAssuranceLevel();
    if (assurance?.nextLevel === 'aal2' && assurance.currentLevel !== 'aal2') {
      if (path.startsWith('/dashboard') && path !== '/dashboard/verify-2fa') {
        const target = new URL('/dashboard/verify-2fa', request.url);
        target.searchParams.set('next', path + request.nextUrl.search);
        return NextResponse.redirect(target);
      }
      if (path.startsWith('/backoffice') && path !== '/backoffice/verify-2fa') {
        const target = new URL('/backoffice/verify-2fa', request.url);
        target.searchParams.set('next', path + request.nextUrl.search);
        return NextResponse.redirect(target);
      }
    }
  }

  if (loginPath) return NextResponse.redirect(new URL(roleHome(role), request.url));
  if (path.startsWith('/backoffice')) {
    if (!['super_admin', 'finance_admin', 'manager', 'support_admin', 'task_uploader'].includes(role)) {
      return NextResponse.redirect(new URL(roleHome(role), request.url));
    }
    if (role === 'finance_admin' && !path.startsWith('/backoffice/finance') && !path.startsWith('/backoffice/notifications') && !path.startsWith('/backoffice/login') && path !== '/backoffice/verify-2fa') {
      return NextResponse.redirect(new URL('/backoffice/finance', request.url));
    }
    if (role === 'manager' && (path.startsWith('/backoffice/admins') || path.startsWith('/backoffice/settings') || path.startsWith('/backoffice/finance'))) {
      return NextResponse.redirect(new URL('/backoffice', request.url));
    }
    if (role === 'support_admin' && !(path.startsWith('/backoffice/users') || path.startsWith('/backoffice/support') || path.startsWith('/backoffice/notifications') || path.startsWith('/backoffice/audit-logs') || path === '/backoffice/verify-2fa')) {
      return NextResponse.redirect(new URL('/backoffice/support', request.url));
    }
    if (role === 'task_uploader' && !(path === '/backoffice' || path.startsWith('/backoffice/tasks') || path.startsWith('/backoffice/news') || path.startsWith('/backoffice/support') || path.startsWith('/backoffice/notifications') || path === '/backoffice/verify-2fa')) {
      return NextResponse.redirect(new URL('/backoffice/tasks', request.url));
    }
    if (role === 'task_uploader' && path === '/backoffice') {
      return NextResponse.redirect(new URL('/backoffice/tasks', request.url));
    }
  }
  if (path.startsWith('/advertiser') && role !== 'advertiser' && role !== 'super_admin') {
    return NextResponse.redirect(new URL(roleHome(role), request.url));
  }
  if (path.startsWith('/dashboard') && !['tasker', 'customer'].includes(role)) {
    return NextResponse.redirect(new URL(roleHome(role), request.url));
  }
  return response;
}

export const config = {
  matcher: ['/dashboard/:path*', '/advertiser/:path*', '/backoffice/:path*', '/login', '/backoffice/login', '/advertiser/login'],
};
