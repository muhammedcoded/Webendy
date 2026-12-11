import { NextResponse, type NextRequest } from 'next/server';
import { createClient } from '@/lib/supabase/server';

export const dynamic = 'force-dynamic';

export async function POST(_request: NextRequest, context: { params: Promise<{ id: string }> }) {
  try {
    const supabase = await createClient();
    const { data: { user }, error: authError } = await supabase.auth.getUser();
    if (authError || !user) return NextResponse.json({ error: 'Authentication required.' }, { status: 401 });
    const { id } = await context.params;
    if (!/^[0-9a-f-]{36}$/i.test(id)) return NextResponse.json({ error: 'Invalid product ID.' }, { status: 400 });
    const { data: remaining, error } = await supabase.rpc('feature_product_with_premium_allowance', { p_product_id: id });
    if (error) return NextResponse.json({ error: error.message }, { status: 400 });
    return NextResponse.json({ ok: true, remainingFreeFeatures: Number(remaining) });
  } catch (error) {
    console.error('Product feature error:', error);
    return NextResponse.json({ error: 'Unable to feature this product right now.' }, { status: 500 });
  }
}
