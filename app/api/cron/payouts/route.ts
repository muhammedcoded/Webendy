import {NextResponse} from 'next/server';
import {createAdminClient} from '@/lib/supabase/admin';
export const dynamic='force-dynamic';
export async function GET(request:Request){
 try{
  const secret=process.env.CRON_SECRET;if(!secret||request.headers.get('authorization')!==`Bearer ${secret}`)return NextResponse.json({error:'Unauthorized'},{status:401});
  if(process.env.PAYSTACK_TRANSFER_ENABLED!=='true'||!process.env.PAYSTACK_SECRET_KEY)return NextResponse.json({error:'Paystack transfers are not enabled.'},{status:503});
  const admin=createAdminClient();const{data:setting,error:settingError}=await admin.from('platform_settings').select('value').eq('key','payout_processing_mode').maybeSingle();if(settingError)throw settingError;
  const mode=String(setting?.value||'"manual"').replaceAll('"','');if(mode!=='automatic')return NextResponse.json({ok:true,mode,processed:0,message:'Payout mode is manual.'});
  const today=new Intl.DateTimeFormat('en-CA',{timeZone:'Africa/Lagos',year:'numeric',month:'2-digit',day:'2-digit'}).format(new Date());
  const{data:pending,error}=await admin.from('withdrawal_requests').select('id,payout_reference,amount_kobo,bank_accounts(recipient_code)').eq('status','pending').lte('scheduled_for',today).order('scheduled_for',{ascending:true}).limit(50);if(error)throw error;
  let submitted=0;const results=[];
  for(const payout of pending||[]){
   const bank=Array.isArray(payout.bank_accounts)?payout.bank_accounts[0]:payout.bank_accounts;if(!bank?.recipient_code){results.push({id:payout.id,status:'skipped',reason:'Missing verified Paystack recipient'});continue;}
   const{data:locked,error:lockError}=await admin.from('withdrawal_requests').update({status:'processing'}).eq('id',payout.id).eq('status','pending').select('id').maybeSingle();if(lockError||!locked)continue;
   try{
    const response=await fetch('https://api.paystack.co/transfer',{method:'POST',headers:{Authorization:`Bearer ${process.env.PAYSTACK_SECRET_KEY}`,'Content-Type':'application/json'},body:JSON.stringify({source:'balance',amount:payout.amount_kobo,recipient:bank.recipient_code,reason:`Webendy payout ${payout.payout_reference}`,reference:payout.payout_reference}),cache:'no-store'});
    const transfer=await response.json();if(!response.ok||!transfer.status||!transfer.data?.transfer_code){await admin.from('withdrawal_requests').update({failure_reason:transfer.message||'Paystack did not accept the automatic transfer.'}).eq('id',payout.id);results.push({id:payout.id,status:'processing',reason:transfer.message||'Transfer needs reconciliation'});continue;}
    await admin.from('withdrawal_requests').update({paystack_transfer_code:transfer.data.transfer_code,transfer_reference:transfer.data.reference||payout.payout_reference}).eq('id',payout.id);submitted++;results.push({id:payout.id,status:'submitted'});
   }catch(e){await admin.from('withdrawal_requests').update({failure_reason:e instanceof Error?e.message:'Transfer request failed; reconciliation required.'}).eq('id',payout.id);results.push({id:payout.id,status:'processing',reason:'Transfer needs reconciliation'});}
  }
  return NextResponse.json({ok:true,mode,scheduledDate:today,submitted,results});
 }catch(e){return NextResponse.json({error:e instanceof Error?e.message:'Unable to process scheduled payouts.'},{status:500});}
}
