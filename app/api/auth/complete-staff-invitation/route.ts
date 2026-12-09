import { NextResponse, type NextRequest } from 'next/server';
import { createClient } from '@/lib/supabase/server';
import { createAdminClient } from '@/lib/supabase/admin';

export const dynamic = 'force-dynamic';
const STAFF_ROLES = ['finance_admin', 'manager', 'support_admin', 'task_uploader'] as const;

export async function POST(_request: NextRequest) {
  try {
    const supabase = await createClient();
    const { data: { user }, error: authError } = await supabase.auth.getUser();
    if (authError || !user) return NextResponse.json({ error: 'Your invitation session is invalid or expired. Please open the invitation email again.' }, { status: 401 });

    const admin = createAdminClient();
    const { data: profile, error: profileError } = await admin
      .from('profiles').select('primary_role, account_status').eq('id', user.id).maybeSingle();
    if (profileError) throw profileError;
    if (!profile || profile.account_status !== 'pending_verification' || !STAFF_ROLES.includes(profile.primary_role as typeof STAFF_ROLES[number])) {
      return NextResponse.json({ error: 'This account does not have a pending staff invitation.' }, { status: 409 });
    }

    const { data: roleRows, error: roleError } = await admin.from('user_roles').select('role').eq('user_id', user.id);
    if (roleError) throw roleError;
    if (!roleRows?.some(row => STAFF_ROLES.includes(row.role as typeof STAFF_ROLES[number]))) {
      return NextResponse.json({ error: 'No valid staff role is assigned to this invitation.' }, { status: 403 });
    }

    const { error: updateError } = await admin.from('profiles').update({ account_status: 'active' }).eq('id', user.id);
    if (updateError) throw updateError;
    await admin.from('audit_logs').insert({ actor_id: user.id, action: 'staff_invitation_completed', entity_type: 'user', entity_id: user.id, after_data: { role: profile.primary_role } });
    return NextResponse.json({ ok: true, message: 'Your Webendy staff account is ready. You can now sign in.' });
  } catch (error) {
    console.error('Complete staff invitation failed', error);
    return NextResponse.json({ error: error instanceof Error ? error.message : 'Unable to complete staff invitation.' }, { status: 500 });
  }
}
