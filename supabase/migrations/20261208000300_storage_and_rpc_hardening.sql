begin;

-- One stable idempotency key per withdrawal submission.
alter table public.withdrawal_requests add column if not exists request_key text;
create unique index if not exists withdrawal_requests_request_key_uq on public.withdrawal_requests(request_key) where request_key is not null;

-- A payment webhook may qualify a referral through the service-role server handler.
create or replace function public.qualify_referral(p_referred_user_id uuid)
returns uuid language plpgsql security definer set search_path = public as $$
declare v_referral public.referrals; v_reward bigint; v_ledger uuid;
begin
  if auth.uid() is not null and not public.has_role(array['finance_admin','super_admin','manager']::public.app_role[]) then raise exception 'Not authorised to qualify referrals'; end if;
  select * into v_referral from public.referrals where referred_user_id=p_referred_user_id for update;
  if not found then raise exception 'Referral not found'; end if;
  if v_referral.status='rewarded' then select id into v_ledger from public.wallet_ledger where idempotency_key='affiliate-referral:'||v_referral.id::text; return v_ledger; end if;
  select (value#>>'{}')::bigint into v_reward from public.platform_settings where key='affiliate_reward_kobo';
  v_ledger:=public.credit_wallet(v_referral.referrer_id,'affiliate',coalesce(v_reward,200000),'affiliate_referral','referral',v_referral.id,'affiliate-referral:'||v_referral.id::text,'Qualified referral reward',auth.uid());
  update public.referrals set status='rewarded',qualified_at=coalesce(qualified_at,now()),rewarded_at=now() where id=v_referral.id;
  insert into public.earnings(user_id,wallet_type,source_type,source_id,amount_kobo,status,approved_by,approved_at,ledger_id)
  values(v_referral.referrer_id,'affiliate','affiliate',v_referral.id,coalesce(v_reward,200000),'available',auth.uid(),now(),v_ledger)
  on conflict(source_type,source_id,user_id) do update set status='available',ledger_id=excluded.ledger_id;
  return v_ledger;
end; $$;

-- Replace withdrawal function with persisted idempotency key.
create or replace function public.request_withdrawal(p_wallet_type public.wallet_type,p_amount_kobo bigint,p_bank_account_id uuid,p_idempotency_key text)
returns uuid language plpgsql security definer set search_path = public as $$
declare v_user uuid:=auth.uid(); v_bank public.bank_accounts; v_wallet public.wallets; v_id uuid; v_reference text; v_day int; v_scheduled date; v_min bigint;
begin
  if v_user is null then raise exception 'Authentication required'; end if;
  if p_amount_kobo<=0 or coalesce(trim(p_idempotency_key),'')='' then raise exception 'Valid amount and request key are required'; end if;
  select id into v_id from public.withdrawal_requests where request_key=p_idempotency_key;
  if v_id is not null then return v_id; end if;
  select * into v_bank from public.bank_accounts where id=p_bank_account_id and user_id=v_user and verification_status='verified';
  if not found then raise exception 'Select a verified bank account'; end if;
  if p_wallet_type='affiliate' then
    select (value#>>'{}')::bigint into v_min from public.platform_settings where key='affiliate_min_withdrawal_kobo';
    if p_amount_kobo<coalesce(v_min,600000) then raise exception 'Affiliate withdrawal minimum is ₦6,000'; end if;
  end if;
  select * into v_wallet from public.wallets where user_id=v_user and wallet_type=p_wallet_type for update;
  if not found or v_wallet.balance_kobo<p_amount_kobo then raise exception 'Insufficient available balance'; end if;
  if exists(select 1 from public.withdrawal_requests where user_id=v_user and requested_at>=date_trunc('week',now()) and requested_at<date_trunc('week',now())+interval '7 days') then raise exception 'Only one withdrawal request is allowed per weekly cycle'; end if;
  v_day:=extract(isodow from now());
  if p_wallet_type='affiliate' then v_scheduled:=current_date+case when v_day<=2 then 2-v_day else 9-v_day end;
  else v_scheduled:=current_date+case when v_day<=5 then 5-v_day else 12-v_day end; end if;
  v_reference:='WD-'||to_char(now(),'YYMMDD')||'-'||upper(substr(replace(gen_random_uuid()::text,'-',''),1,8));
  update public.wallets set balance_kobo=balance_kobo-p_amount_kobo,updated_at=now() where id=v_wallet.id returning * into v_wallet;
  insert into public.withdrawal_requests(payout_reference,request_key,user_id,wallet_type,bank_account_id,amount_kobo,status,scheduled_for)
  values(v_reference,p_idempotency_key,v_user,p_wallet_type,p_bank_account_id,p_amount_kobo,'pending',v_scheduled) returning id into v_id;
  insert into public.wallet_ledger(wallet_id,user_id,wallet_type,direction,amount_kobo,balance_after_kobo,transaction_type,reference_type,reference_id,idempotency_key,description)
  values(v_wallet.id,v_user,p_wallet_type,'debit',p_amount_kobo,v_wallet.balance_kobo,'withdrawal_reserve','withdrawal',v_id,'withdrawal:'||v_id::text,'Withdrawal request reserved pending payout');
  return v_id;
end; $$;

-- Advertiser campaign rows must be created via the draft RPC, not direct inserts.
revoke insert on public.campaigns from authenticated;
revoke insert,update,delete on public.campaign_tasks from authenticated;

-- Shops can be managed by their authenticated owner under RLS.
grant insert,update,delete on public.business_profiles,public.products to authenticated;

-- Staff can read financial and operational data; writes still go through privileged RPCs.
grant select on public.profiles,public.user_roles,public.audit_logs,public.wallets,public.wallet_ledger,public.earnings,public.withdrawal_requests,public.payment_transactions,public.refunds,public.bank_accounts,public.user_subscriptions,public.referrals,public.campaigns,public.campaign_tasks,public.task_assignments to authenticated;

-- Private storage buckets. User-owned files remain private; public product images are delivered through signed/public URLs as configured.
insert into storage.buckets(id,name,public,file_size_limit,allowed_mime_types) values
 ('avatars','avatars',true,5242880,array['image/jpeg','image/png','image/webp']),
 ('product-images','product-images',true,10485760,array['image/jpeg','image/png','image/webp']),
 ('campaign-creatives','campaign-creatives',false,20971520,array['image/jpeg','image/png','image/webp','video/mp4']),
 ('task-proofs','task-proofs',false,10485760,array['image/jpeg','image/png','image/webp','application/pdf']),
 ('news-assets','news-assets',true,10485760,array['image/jpeg','image/png','image/webp'])
on conflict(id) do nothing;

create policy avatars_read_public on storage.objects for select using(bucket_id='avatars');
create policy avatars_insert_owner on storage.objects for insert to authenticated with check(bucket_id='avatars' and (storage.foldername(name))[1]=auth.uid()::text);
create policy avatars_update_owner on storage.objects for update to authenticated using(bucket_id='avatars' and (storage.foldername(name))[1]=auth.uid()::text) with check(bucket_id='avatars' and (storage.foldername(name))[1]=auth.uid()::text);
create policy product_images_read_public on storage.objects for select using(bucket_id='product-images');
create policy product_images_owner_insert on storage.objects for insert to authenticated with check(bucket_id='product-images' and (storage.foldername(name))[1]=auth.uid()::text);
create policy product_images_owner_update on storage.objects for update to authenticated using(bucket_id='product-images' and (storage.foldername(name))[1]=auth.uid()::text) with check(bucket_id='product-images' and (storage.foldername(name))[1]=auth.uid()::text);
create policy campaign_creatives_owner_read on storage.objects for select to authenticated using(bucket_id='campaign-creatives' and ((storage.foldername(name))[1]=auth.uid()::text or public.is_staff()));
create policy campaign_creatives_owner_insert on storage.objects for insert to authenticated with check(bucket_id='campaign-creatives' and (storage.foldername(name))[1]=auth.uid()::text);
create policy task_proofs_owner_or_reviewer_read on storage.objects for select to authenticated using(bucket_id='task-proofs' and ((storage.foldername(name))[1]=auth.uid()::text or public.has_role(array['super_admin','manager','support_admin']::public.app_role[])));
create policy task_proofs_owner_insert on storage.objects for insert to authenticated with check(bucket_id='task-proofs' and (storage.foldername(name))[1]=auth.uid()::text);
create policy news_assets_read_public on storage.objects for select using(bucket_id='news-assets');
create policy news_assets_staff_insert on storage.objects for insert to authenticated with check(bucket_id='news-assets' and public.has_role(array['super_admin','manager','support_admin']::public.app_role[]));

commit;
