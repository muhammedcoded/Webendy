import { NextResponse, type NextRequest } from 'next/server';
import { randomUUID } from 'node:crypto';
import { createClient as createSupabaseServerClient } from '@/lib/supabase/server';
import { createAdminClient } from '@/lib/supabase/admin';

export const dynamic = 'force-dynamic';

export async function POST(request: NextRequest) {
  try {
    const supabase = await createSupabaseServerClient();
    const { data: { user } } = await supabase.auth.getUser();
    if (!user?.email) return NextResponse.json({ error: 'Authentication required.' }, { status: 401 });
    const secret = process.env.PAYSTACK_SECRET_KEY;
    const appUrl = process.env.NEXT_PUBLIC_APP_URL;
    if (!secret || !appUrl) return NextResponse.json({ error: 'Payment service is not configured.' }, { status: 503 });

    const { data: profile } = await supabase.from('profiles').select('primary_role').eq('id', user.id).single();
    const body = await request.json();
    const requestedReturnTo = String(body?.returnTo || '/dashboard');
    const returnTo = requestedReturnTo.startsWith('/') && !requestedReturnTo.startsWith('//') ? requestedReturnTo : '/dashboard';
    const purpose = String(body?.purpose || '');
    const admin = createAdminClient();
    let amountKobo = 0;
    let relatedId: string | null = null;
    let walletType = 'task';

    if (purpose === 'campaign') {
      if (profile?.primary_role !== 'advertiser') return NextResponse.json({ error: 'Advertiser account required.' }, { status: 403 });
      relatedId = String(body?.campaignId || '');
      const { data: payable, error: payableError } = await supabase.rpc('get_campaign_payable_kobo', { p_campaign_id: relatedId });
      if (payableError) return NextResponse.json({ error: payableError.message }, { status: 400 });
      const { data: campaign, error } = await admin.from('campaigns').select('id,advertiser_id,budget_kobo,task_reward_pool_kobo,platform_revenue_kobo,platform_fee_kobo,vat_kobo,total_due_kobo,status').eq('id', relatedId).eq('advertiser_id', user.id).single();
      if (error || !campaign || campaign.status !== 'draft') return NextResponse.json({ error: 'Campaign draft not found.' }, { status: 404 });
      amountKobo = Number(payable);
      const fee = Number(campaign.platform_fee_kobo);
      const vat = Number(campaign.vat_kobo);
      await admin.from('campaigns').update({ total_due_kobo: amountKobo, status: 'pending_payment' }).eq('id', campaign.id);
      const orderNumber = `WBO-${Date.now()}-${randomUUID().slice(0, 6).toUpperCase()}`;
      const { error: orderError } = await admin.from('campaign_orders').insert({ campaign_id: campaign.id, advertiser_id: user.id, order_number: orderNumber, subtotal_kobo: Number(campaign.budget_kobo), platform_fee_kobo: Number(campaign.platform_revenue_kobo ?? fee), vat_kobo: vat, total_kobo: amountKobo, task_reward_pool_kobo: Number(campaign.task_reward_pool_kobo ?? 0), platform_revenue_kobo: Number(campaign.platform_revenue_kobo ?? fee), payment_status: 'initialized' });
      if (orderError) { await admin.from('campaigns').update({ status: 'draft' }).eq('id', relatedId); throw orderError; }
    } else if (purpose === 'subscription') {
      if (!['tasker','customer'].includes(profile?.primary_role||'')) return NextResponse.json({ error: 'Tasker account required.' }, { status: 403 });
      const planId = String(body?.planId || '');
      const { data: plan, error } = await admin.from('subscription_plans').select('id,amount_kobo,active').eq('id', planId).single();
      if (error || !plan || !plan.active) return NextResponse.json({ error: 'Subscription plan is unavailable.' }, { status: 404 });
      amountKobo = Number(plan.amount_kobo);
      const { data: subscription, error: subError } = await admin.from('user_subscriptions').insert({ user_id: user.id, plan_id: plan.id, amount_kobo: amountKobo, status: 'pending' }).select('id').single();
      if (subError) throw subError;
      relatedId = subscription.id;
    } else if (purpose === 'wallet_funding') {
      walletType = ['advertiser','cash'].includes(String(body?.walletType)) ? String(body.walletType) : 'task';
      if (walletType === 'advertiser' && profile?.primary_role !== 'advertiser') return NextResponse.json({ error: 'Advertiser account required to fund the advertiser wallet.' }, { status: 403 });
      if (walletType === 'task' && !['tasker','customer'].includes(profile?.primary_role||'')) return NextResponse.json({ error: 'Tasker account required to fund the task wallet.' }, { status: 403 });
      if (walletType === 'cash' && !['tasker','customer'].includes(profile?.primary_role||'')) return NextResponse.json({ error: 'Tasker account required to fund the Airtime & Data wallet.' }, { status: 403 });
      const naira = Number(body?.amountNaira);
      if (!Number.isFinite(naira) || naira < 1000 || naira > 5000000) return NextResponse.json({ error: 'Enter a funding amount between ₦1,000 and ₦5,000,000.' }, { status: 400 });
      amountKobo = Math.round(naira * 100);
    } else {
      return NextResponse.json({ error: 'Unsupported payment purpose.' }, { status: 400 });
    }

    const reference = `WENDY-${Date.now()}-${randomUUID().replaceAll('-', '').slice(0, 10).toUpperCase()}`;
    const { error: txError } = await admin.from('payment_transactions').insert({ user_id: user.id, purpose, related_id: relatedId, amount_kobo: amountKobo, currency: 'NGN', status: 'initialized', provider: 'paystack', provider_reference: reference, funding_wallet_type: walletType, raw_response: { wallet_type: walletType } });
    if (txError) { if (purpose === 'campaign' && relatedId) { await admin.from('campaigns').update({ status: 'draft' }).eq('id', relatedId); await admin.from('campaign_orders').update({ payment_status: 'failed' }).eq('campaign_id', relatedId).eq('payment_status', 'initialized'); } if (purpose === 'subscription' && relatedId) await admin.from('user_subscriptions').update({status:'cancelled'}).eq('id',relatedId); throw txError; }

    let paystackResponse: Response;
    let result: any;
    try {
      paystackResponse = await fetch('https://api.paystack.co/transaction/initialize', {
        method: 'POST', headers: { Authorization: `Bearer ${secret}`, 'Content-Type': 'application/json' },
        body: JSON.stringify({ email: user.email, amount: amountKobo, currency: 'NGN', reference, callback_url: `${appUrl}/payment/callback?returnTo=${encodeURIComponent(returnTo)}`, metadata: { user_id: user.id, purpose, related_id: relatedId, wallet_type: walletType } }),
        cache: 'no-store',
      });
      result = await paystackResponse.json();
    } catch (networkError) {
      await admin.from('payment_transactions').update({ status: 'failed', raw_response: { message: 'Paystack initialization request failed before a response was received.' } }).eq('provider_reference', reference);
      if (purpose === 'campaign' && relatedId) { await admin.from('campaigns').update({ status: 'draft' }).eq('id', relatedId); await admin.from('campaign_orders').update({ payment_status: 'failed' }).eq('campaign_id', relatedId).eq('payment_status', 'initialized'); } if (purpose === 'subscription' && relatedId) await admin.from('user_subscriptions').update({status:'cancelled'}).eq('id',relatedId);
      throw networkError;
    }
    if (!paystackResponse.ok || !result.status || !result.data?.authorization_url) {
      await admin.from('payment_transactions').update({ status: 'failed', raw_response: result }).eq('provider_reference', reference);
      if (purpose === 'campaign' && relatedId) { await admin.from('campaigns').update({ status: 'draft' }).eq('id', relatedId); await admin.from('campaign_orders').update({ payment_status: 'failed' }).eq('campaign_id', relatedId).eq('payment_status', 'initialized'); } if (purpose === 'subscription' && relatedId) await admin.from('user_subscriptions').update({status:'cancelled'}).eq('id',relatedId);
      return NextResponse.json({ error: result.message || 'Unable to initialize payment.' }, { status: 502 });
    }
    await admin.from('payment_transactions').update({ authorization_url: result.data.authorization_url, raw_response: result.data }).eq('provider_reference', reference);
    return NextResponse.json({ authorizationUrl: result.data.authorization_url, reference });
  } catch (error) {
    console.error('Paystack initialize error:', error);
    return NextResponse.json({ error: error instanceof Error ? error.message : 'Payment initialization failed.' }, { status: 500 });
  }
}
