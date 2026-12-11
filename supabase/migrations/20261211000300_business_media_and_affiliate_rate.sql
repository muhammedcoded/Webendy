-- Business logo and cover image support plus the agreed 40% referral reward rate.
alter table public.business_profiles add column if not exists cover_url text;

insert into storage.buckets(id,name,public,file_size_limit,allowed_mime_types)
values('business-assets','business-assets',true,5242880,array['image/jpeg','image/png','image/webp'])
on conflict(id) do update set public=true,file_size_limit=5242880,allowed_mime_types=array['image/jpeg','image/png','image/webp'];

drop policy if exists business_assets_public_read on storage.objects;
create policy business_assets_public_read on storage.objects for select using(bucket_id='business-assets');
drop policy if exists business_assets_owner_insert on storage.objects;
create policy business_assets_owner_insert on storage.objects for insert to authenticated
with check(bucket_id='business-assets' and (storage.foldername(name))[1]=auth.uid()::text);
drop policy if exists business_assets_owner_update on storage.objects;
create policy business_assets_owner_update on storage.objects for update to authenticated
using(bucket_id='business-assets' and (storage.foldername(name))[1]=auth.uid()::text)
with check(bucket_id='business-assets' and (storage.foldername(name))[1]=auth.uid()::text);
drop policy if exists business_assets_owner_delete on storage.objects;
create policy business_assets_owner_delete on storage.objects for delete to authenticated
using(bucket_id='business-assets' and (storage.foldername(name))[1]=auth.uid()::text);

-- ₦2,000 from a ₦5,000 qualifying subscription and ₦6,000 from a ₦15,000 subscription.
-- The existing qualification function reads these settings and calculates from the paid subscription amount.
insert into public.platform_settings(key,value,description) values
 ('affiliate_reward_mode','"percentage"','Affiliate reward is calculated as a percentage of the qualifying paid subscription.'),
 ('affiliate_reward_percentage_bps','4000','Affiliate reward percentage in basis points. 4000 means 40%.')
on conflict(key) do update set value=excluded.value,description=excluded.description,updated_at=now();


-- Correct wallet-specific withdrawal thresholds and allow Tuesday affiliate plus Friday task requests in one week.
create or replace function public.request_withdrawal(p_wallet_type public.wallet_type,p_amount_kobo bigint,p_bank_account_id uuid,p_idempotency_key text)
returns uuid language plpgsql security definer set search_path=public as $$
declare v_user uuid:=auth.uid(); v_bank public.bank_accounts; v_task_wallet public.wallets; v_aff_wallet public.wallets; v_id uuid; v_reference text; v_day int; v_today date; v_week_start timestamptz; v_scheduled date; v_task_amount bigint:=0; v_affiliate_amount bigint:=0; v_total bigint:=0;
begin
 if v_user is null then raise exception 'Authentication required'; end if;
 if p_amount_kobo<=0 or coalesce(trim(p_idempotency_key),'')='' then raise exception 'Enter a valid withdrawal amount'; end if;
 perform 1 from public.profiles where id=v_user for update;
 select id into v_id from public.withdrawal_requests where request_key=p_idempotency_key;
 if v_id is not null then return v_id; end if;
 v_today:=(now() at time zone 'Africa/Lagos')::date;
 v_week_start:=date_trunc('week',now() at time zone 'Africa/Lagos') at time zone 'Africa/Lagos';
 if p_wallet_type='affiliate' then
   if exists(select 1 from public.withdrawal_requests where user_id=v_user and wallet_type in ('affiliate','combined') and requested_at>=v_week_start and requested_at<v_week_start+interval '7 days') then raise exception 'You already submitted an affiliate payout request this week'; end if;
 else
   if exists(select 1 from public.withdrawal_requests where user_id=v_user and wallet_type in ('task','combined') and requested_at>=v_week_start and requested_at<v_week_start+interval '7 days') then raise exception 'You already submitted a task payout request this week'; end if;
 end if;
 select * into v_bank from public.bank_accounts where id=p_bank_account_id and user_id=v_user and verification_status='verified';
 if not found then raise exception 'Select a verified bank account'; end if;
 select * into v_task_wallet from public.wallets where user_id=v_user and wallet_type='task' for update;
 select * into v_aff_wallet from public.wallets where user_id=v_user and wallet_type='affiliate' for update;
 if p_wallet_type='affiliate' then
   v_affiliate_amount:=p_amount_kobo;
   if coalesce(v_aff_wallet.balance_kobo,0)<v_affiliate_amount then raise exception 'Invalid balance. Your affiliate wallet does not contain this amount'; end if;
 elsif p_wallet_type='task' then
   if coalesce(v_task_wallet.balance_kobo,0)<600000 then raise exception 'Task earnings must reach the ₦6,000 withdrawal threshold'; end if;
   if p_amount_kobo<600000 then raise exception 'Task earnings withdrawal must be at least ₦6,000'; end if;
   v_task_amount:=p_amount_kobo;
   if coalesce(v_task_wallet.balance_kobo,0)<v_task_amount then raise exception 'Invalid balance. Your task wallet does not contain this amount'; end if;
 elsif p_wallet_type='combined' then
   if coalesce(v_task_wallet.balance_kobo,0)<600000 then raise exception 'Your task wallet must reach ₦6,000 before requesting a combined payout'; end if;
   if p_amount_kobo<600000 then raise exception 'Combined payout must be at least ₦6,000'; end if;
   v_total:=coalesce(v_task_wallet.balance_kobo,0)+coalesce(v_aff_wallet.balance_kobo,0);
   if v_total<p_amount_kobo then raise exception 'Invalid balance. Your combined wallets do not contain this amount'; end if;
   v_task_amount:=least(coalesce(v_task_wallet.balance_kobo,0),p_amount_kobo);
   v_affiliate_amount:=p_amount_kobo-v_task_amount;
 else raise exception 'Unsupported withdrawal wallet type'; end if;
 v_day:=extract(isodow from v_today);
 if p_wallet_type='affiliate' then v_scheduled:=v_today+case when v_day<=2 then 2-v_day else 9-v_day end;
 else v_scheduled:=v_today+case when v_day<=5 then 5-v_day else 12-v_day end; end if;
 v_reference:='WD-'||to_char(now(),'YYMMDD')||'-'||upper(substr(replace(gen_random_uuid()::text,'-',''),1,8));
 if v_task_amount>0 then
   update public.wallets set balance_kobo=balance_kobo-v_task_amount,updated_at=now() where id=v_task_wallet.id returning * into v_task_wallet;
   insert into public.wallet_ledger(wallet_id,user_id,wallet_type,direction,amount_kobo,balance_after_kobo,transaction_type,reference_type,idempotency_key,description) values(v_task_wallet.id,v_user,'task','debit',v_task_amount,v_task_wallet.balance_kobo,'withdrawal_reserve','withdrawal','withdrawal-task:'||p_idempotency_key,'Task wallet reserved for payout');
 end if;
 if v_affiliate_amount>0 then
   update public.wallets set balance_kobo=balance_kobo-v_affiliate_amount,updated_at=now() where id=v_aff_wallet.id returning * into v_aff_wallet;
   insert into public.wallet_ledger(wallet_id,user_id,wallet_type,direction,amount_kobo,balance_after_kobo,transaction_type,reference_type,idempotency_key,description) values(v_aff_wallet.id,v_user,'affiliate','debit',v_affiliate_amount,v_aff_wallet.balance_kobo,'withdrawal_reserve','withdrawal','withdrawal-affiliate:'||p_idempotency_key,'Affiliate wallet reserved for payout');
 end if;
 insert into public.withdrawal_requests(payout_reference,request_key,user_id,wallet_type,bank_account_id,amount_kobo,task_amount_kobo,affiliate_amount_kobo,status,scheduled_for)
 values(v_reference,p_idempotency_key,v_user,p_wallet_type,p_bank_account_id,p_amount_kobo,v_task_amount,v_affiliate_amount,'pending',v_scheduled) returning id into v_id;
 update public.wallet_ledger set reference_id=v_id where idempotency_key in ('withdrawal-task:'||p_idempotency_key,'withdrawal-affiliate:'||p_idempotency_key);
 if v_task_amount>0 then perform public.allocate_withdrawal_earnings(v_id,v_user,'task',v_task_amount); end if;
 if v_affiliate_amount>0 then perform public.allocate_withdrawal_earnings(v_id,v_user,'affiliate',v_affiliate_amount); end if;
 return v_id;
end; $$;
grant execute on function public.request_withdrawal(public.wallet_type,bigint,uuid,text) to authenticated;

-- Withdrawal processing defaults to manual until Super Admin explicitly enables automation.
insert into public.platform_settings(key,value,description)
values('payout_processing_mode','"manual"','manual or automatic Paystack transfer processing for scheduled withdrawals.')
on conflict(key) do nothing;
