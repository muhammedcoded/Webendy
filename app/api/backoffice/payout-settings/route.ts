import {NextResponse} from 'next/server';
import {createClient} from '@/lib/supabase/server';
import {createAdminClient} from '@/lib/supabase/admin';
export const dynamic='force-dynamic';
export async function GET(){
 try{
  const session=await createClient();const{data:{user}}=await session.auth.getUser();
  if(!user)return NextResponse.json({error:'Authentication required.'},{status:401});
  const{data:profile}=await session.from('profiles').select('primary_role,account_status').eq('id',user.id).single();
  if(!profile||!['super_admin','finance_admin'].includes(profile.primary_role)||profile.account_status!=='active')return NextResponse.json({error:'Finance permission required.'},{status:403});
  const admin=createAdminClient();const{data,error}=await admin.from('platform_settings').select('value').eq('key','payout_processing_mode').maybeSingle();if(error)throw error;
  return NextResponse.json({mode:String(data?.value||'"manual"').replaceAll('"',''),canManage:profile.primary_role==='super_admin',transfersEnabled:process.env.PAYSTACK_TRANSFER_ENABLED==='true',cronConfigured:!!process.env.CRON_SECRET});
 }catch(e){return NextResponse.json({error:e instanceof Error?e.message:'Unable to load payout settings.'},{status:500});}
}
export async function POST(request:Request){
 try{
  const session=await createClient();const{data:{user}}=await session.auth.getUser();if(!user)return NextResponse.json({error:'Authentication required.'},{status:401});
  const{data:profile}=await session.from('profiles').select('primary_role,account_status').eq('id',user.id).single();
  if(profile?.primary_role!=='super_admin'||profile.account_status!=='active')return NextResponse.json({error:'Only an active Super Admin can change payout mode.'},{status:403});
  if(process.env.PAYSTACK_TRANSFER_ENABLED!=='true')return NextResponse.json({error:'Enable and verify Paystack live Transfers before switching to automatic payouts.'},{status:409});
  if(!process.env.CRON_SECRET)return NextResponse.json({error:'Configure CRON_SECRET and the scheduled Railway Cron service before enabling automatic payouts.'},{status:409});
  const body=await request.json();const mode=body?.mode;if(!['manual','automatic'].includes(mode))return NextResponse.json({error:'Choose manual or automatic processing.'},{status:400});
  const admin=createAdminClient();const{error}=await admin.from('platform_settings').upsert({key:'payout_processing_mode',value:JSON.stringify(mode),description:'Controls whether scheduled withdrawals are processed manually by Finance or automatically through Paystack.'},{onConflict:'key'});if(error)throw error;
  return NextResponse.json({ok:true,mode});
 }catch(e){return NextResponse.json({error:e instanceof Error?e.message:'Unable to update payout settings.'},{status:500});}
}
