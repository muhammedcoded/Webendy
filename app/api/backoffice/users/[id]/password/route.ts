import {NextRequest,NextResponse} from 'next/server';
import {createClient} from '@/lib/supabase/server';
import {createAdminClient} from '@/lib/supabase/admin';
export const dynamic='force-dynamic';
async function guard(){
 const session=await createClient();
 const{data:{user}}=await session.auth.getUser();
 if(!user)return{error:NextResponse.json({error:'Authentication required.'},{status:401})};
 const admin=createAdminClient();
 const{data:actor}=await admin.from('profiles').select('primary_role,account_status').eq('id',user.id).single();
 if(actor?.primary_role!=='super_admin'||actor.account_status!=='active')return{error:NextResponse.json({error:'Only an active Super Admin can manually change user passwords.'},{status:403})};
 return{user,admin};
}
export async function PUT(request:NextRequest,{params}:{params:Promise<{id:string}>}){
 try{
  const g=await guard();if(g.error)return g.error;
  const{id}=await params;
  if(!id||id===g.user!.id)return NextResponse.json({error:'You cannot change your own password through user management. Use your own account security settings.'},{status:400});
  const body=await request.json();
  const password=String(body?.password||'');
  if(password.length<10||password.length>128)return NextResponse.json({error:'Password must contain between 10 and 128 characters.'},{status:400});
  const{data:target,error:targetError}=await g.admin!.from('profiles').select('email').eq('id',id).single();
  if(targetError||!target)return NextResponse.json({error:'User account was not found.'},{status:404});
  const{error}=await g.admin!.auth.admin.updateUserById(id,{password});
  if(error)throw error;
  await g.admin!.from('audit_logs').insert({actor_id:g.user!.id,action:'user_password_manually_changed',entity_type:'user',entity_id:id,after_data:{email:target.email,method:'super_admin_manual_password_change'}});
  return NextResponse.json({ok:true,message:`Password changed successfully for ${target.email}.`});
 }catch(e){console.error('Admin manual password change failed',e);return NextResponse.json({error:e instanceof Error?e.message:'Unable to change user password.'},{status:500});}
}
