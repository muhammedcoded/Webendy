import { NextResponse, type NextRequest } from 'next/server';
import { createClient as createSupabaseServerClient } from '@/lib/supabase/server';
import { createAdminClient } from '@/lib/supabase/admin';

export const dynamic = 'force-dynamic';

export async function POST(request: NextRequest) {
  try {
    const supabase = await createSupabaseServerClient();
    const { data: { user } } = await supabase.auth.getUser();
    if (!user) return NextResponse.json({ error: 'Authentication required.' }, { status: 401 });
    const { reference } = await request.json();
    if (!reference || typeof reference !== 'string') return NextResponse.json({ error: 'Payment reference is required.' }, { status: 400 });
    const admin = createAdminClient();
    const { data: transaction } = await admin.from('payment_transactions').select('*').eq('provider_reference', reference).eq('user_id', user.id).single();
    if (!transaction) return NextResponse.json({ error: 'Payment record not found.' }, { status: 404 });
    if (transaction.status === 'success') return NextResponse.json({ ok: true, status: 'success' });
    const response = await fetch(`https://api.paystack.co/transaction/verify/${encodeURIComponent(reference)}`, { headers: { Authorization: `Bearer ${process.env.PAYSTACK_SECRET_KEY}` }, cache: 'no-store' });
    const verified = await response.json();
    if (!response.ok || !verified.status || verified.data?.status !== 'success') return NextResponse.json({ ok: false, status: verified.data?.status || 'pending', message: 'Payment has not been confirmed.' }, { status: 409 });
    if (Number(verified.data.amount) !== Number(transaction.amount_kobo) || verified.data.currency !== 'NGN') return NextResponse.json({ error: 'Verified payment amount or currency does not match the order.' }, { status: 409 });
    const { error } = await admin.rpc('fulfill_successful_payment', { p_provider_reference: reference, p_provider_transaction_id: String(verified.data.id), p_raw_response: verified.data });
    if (error) throw error;
    return NextResponse.json({ ok: true, status: 'success' });
  } catch (error) {
    console.error('Paystack verify error:', error);
    return NextResponse.json({ error: error instanceof Error ? error.message : 'Payment verification failed.' }, { status: 500 });
  }
}
