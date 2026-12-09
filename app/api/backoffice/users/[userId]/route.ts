import { NextRequest, NextResponse } from 'next/server';
import { createClient } from '@/lib/supabase/server';
import { createAdminClient } from '@/lib/supabase/admin';

export const dynamic = 'force-dynamic';

async function requireSuperAdmin() {
  const supabase = await createClient();
  const { data: { user } } = await supabase.auth.getUser();
  if (!user) return { error: NextResponse.json({ error: 'Authentication required.' }, { status: 401 }) };
  const { data: actor, error } = await supabase.from('profiles').select('primary_role,account_status').eq('id', user.id).single();
  if (error || actor?.primary_role !== 'super_admin' || actor?.account_status !== 'active') {
    return { error: NextResponse.json({ error: 'Only an active Super Admin can manage user accounts.' }, { status: 403 }) };
  }
  return { user, supabase };
}

const editableFields = ['full_name','username','phone','date_of_birth','gender','country','state','city','interests','language','preferred_devices'] as const;

export async function PATCH(request: NextRequest, context: { params: Promise<{ userId: string }> }) {
  try {
    const auth = await requireSuperAdmin();
    if ('error' in auth) return auth.error;
    const { userId } = await context.params;
    if (!userId) return NextResponse.json({ error: 'User ID is required.' }, { status: 400 });
    const body = await request.json();
    const updates: Record<string, unknown> = {};
    for (const field of editableFields) if (Object.prototype.hasOwnProperty.call(body, field)) updates[field] = body[field];
    if (!Object.keys(updates).length) return NextResponse.json({ error: 'No editable profile fields were supplied.' }, { status: 400 });
    if (typeof updates.full_name === 'string' && updates.full_name.length > 120) return NextResponse.json({ error: 'Full name is too long.' }, { status: 400 });
    if (typeof updates.phone === 'string' && updates.phone.length > 30) return NextResponse.json({ error: 'Phone number is too long.' }, { status: 400 });
    const admin = createAdminClient();
    const { data: before, error: readError } = await admin.from('profiles').select('id,full_name,username,phone,date_of_birth,gender,country,state,city,interests,language,preferred_devices').eq('id', userId).single();
    if (readError || !before) return NextResponse.json({ error: 'User profile not found.' }, { status: 404 });
    const { data: updated, error } = await admin.from('profiles').update(updates).eq('id', userId).select('id,full_name,username,phone,date_of_birth,gender,country,state,city,interests,language,preferred_devices').single();
    if (error) throw error;
    await admin.from('audit_logs').insert({ actor_id: auth.user.id, action: 'user_profile_updated', entity_type: 'user', entity_id: userId, before_data: before, after_data: updated });
    return NextResponse.json({ ok: true, profile: updated, message: 'User profile updated successfully.' });
  } catch (error) {
    console.error('Admin user profile update failed', error);
    return NextResponse.json({ error: error instanceof Error ? error.message : 'Unable to update user profile.' }, { status: 500 });
  }
}

export async function POST(request: NextRequest, context: { params: Promise<{ userId: string }> }) {
  try {
    const auth = await requireSuperAdmin();
    if ('error' in auth) return auth.error;
    const { userId } = await context.params;
    const admin = createAdminClient();
    const { data: target, error: lookupError } = await admin.auth.admin.getUserById(userId);
    if (lookupError || !target.user?.email) return NextResponse.json({ error: 'User account or email not found.' }, { status: 404 });
    const appUrl = process.env.NEXT_PUBLIC_APP_URL;
    if (!appUrl) return NextResponse.json({ error: 'NEXT_PUBLIC_APP_URL is not configured.' }, { status: 503 });
    const { error } = await auth.supabase.auth.resetPasswordForEmail(target.user.email, { redirectTo: `${appUrl}/auth/callback?next=/reset-password` });
    if (error) throw error;
    await admin.from('audit_logs').insert({ actor_id: auth.user.id, action: 'admin_password_reset_email_sent', entity_type: 'user', entity_id: userId, after_data: { email: target.user.email } });
    return NextResponse.json({ ok: true, message: `Password reset email sent to ${target.user.email}.` });
  } catch (error) {
    console.error('Admin password reset request failed', error);
    return NextResponse.json({ error: error instanceof Error ? error.message : 'Unable to send password reset email.' }, { status: 500 });
  }
}


/** Super Admin can set a user's password directly. Plaintext is never logged or stored by Webendy. */
export async function PUT(request: NextRequest, context: { params: Promise<{ userId: string }> }) {
  try {
    const auth = await requireSuperAdmin();
    if ('error' in auth) return auth.error;
    const { userId } = await context.params;
    if (!userId) return NextResponse.json({ error: 'User ID is required.' }, { status: 400 });
    if (userId === auth.user.id) return NextResponse.json({ error: 'Use your own account settings to change your password.' }, { status: 400 });
    const body = await request.json();
    const password = typeof body.password === 'string' ? body.password : '';
    if (password.length < 10) return NextResponse.json({ error: 'Password must be at least 10 characters.' }, { status: 400 });
    if (password.length > 128) return NextResponse.json({ error: 'Password cannot exceed 128 characters.' }, { status: 400 });
    const admin = createAdminClient();
    const { data: target, error: lookupError } = await admin.auth.admin.getUserById(userId);
    if (lookupError || !target.user) return NextResponse.json({ error: 'User account not found.' }, { status: 404 });
    const { error } = await admin.auth.admin.updateUserById(userId, { password });
    if (error) throw error;
    await admin.from('audit_logs').insert({
      actor_id: auth.user.id,
      action: 'admin_manually_changed_user_password',
      entity_type: 'user',
      entity_id: userId,
      after_data: { email: target.user.email, method: 'super_admin_manual_password_change' }
    });
    return NextResponse.json({ ok: true, message: 'User password updated successfully.' });
  } catch (error) {
    console.error('Admin manual password update failed', error);
    return NextResponse.json({ error: error instanceof Error ? error.message : 'Unable to update user password.' }, { status: 500 });
  }
}
