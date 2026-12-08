import {NextResponse,type NextRequest} from 'next/server';
import {createAdminClient} from '@/lib/supabase/admin';
export const dynamic='force-dynamic';
export async function GET(request:NextRequest){const secret=process.env.CRON_SECRET;if(!secret||request.headers.get('authorization')!==`Bearer ${secret}`)return NextResponse.json({error:'Unauthorized'},{status:401});try{const admin=createAdminClient();const{data,error}=await admin.rpc('activate_scheduled_campaigns');if(error)throw error;return NextResponse.json({ok:true,activated:Number(data||0),checkedAt:new Date().toISOString()});}catch(e){console.error('Campaign cron failed',e);return NextResponse.json({error:e instanceof Error?e.message:'Campaign scheduler failed.'},{status:500});}}
