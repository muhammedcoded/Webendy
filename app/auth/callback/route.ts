import { NextResponse, type NextRequest } from 'next/server';
import { createServerClient } from '@supabase/ssr';

export async function GET(request: NextRequest) {
  const requestUrl = new URL(request.url);
  const code = requestUrl.searchParams.get('code');
  const next = requestUrl.searchParams.get('next');
  const response = NextResponse.redirect(new URL(next && next.startsWith('/') && !next.startsWith('//') ? next : '/dashboard', request.url));
  if (code) {
    const supabase = createServerClient(
      process.env.NEXT_PUBLIC_SUPABASE_URL!,
      process.env.NEXT_PUBLIC_SUPABASE_ANON_KEY!,
      { cookies: { getAll: () => request.cookies.getAll(), setAll: values => values.forEach(({name,value,options}) => response.cookies.set(name,value,options)) } },
    );
    await supabase.auth.exchangeCodeForSession(code);
  }
  return response;
}
