begin;

-- Prevent privilege escalation through profile updates. User-editable profile fields only.
revoke update on public.profiles from authenticated;
grant update(full_name,phone,avatar_url) on public.profiles to authenticated;

-- Email confirmation changes account status to active.
create or replace function public.sync_auth_email_confirmation()
returns trigger language plpgsql security definer set search_path = public as $$
begin
  if old.email_confirmed_at is null and new.email_confirmed_at is not null then
    update public.profiles set email_verified_at=new.email_confirmed_at,account_status='active' where id=new.id;
  end if;
  return new;
end; $$;
drop trigger if exists on_auth_email_confirmed_webendy on auth.users;
create trigger on_auth_email_confirmed_webendy after update of email_confirmed_at on auth.users for each row execute procedure public.sync_auth_email_confirmation();

-- A tasker can only accept a live task. Reward is read from the task record, never from the browser.
create or replace function public.accept_campaign_task(p_campaign_task_id uuid)
returns uuid language plpgsql security definer set search_path = public as $$
declare v_user uuid:=auth.uid(); v_task public.campaign_tasks; v_campaign public.campaigns; v_id uuid;
begin
  if v_user is null or not public.has_role(array['tasker','customer']::public.app_role[]) then raise exception 'Tasker account required'; end if;
  select * into v_task from public.campaign_tasks where id=p_campaign_task_id for update;
  if not found or v_task.status<>'published' then raise exception 'Task is not available'; end if;
  select * into v_campaign from public.campaigns where id=v_task.campaign_id;
  if v_campaign.status<>'running' or (v_campaign.ends_at is not null and v_campaign.ends_at<now()) then raise exception 'Campaign is not active'; end if;
  if v_task.tasker_reward_kobo<=0 then raise exception 'Task reward has not been configured by Webendy'; end if;
  if v_task.approved_quantity >= v_task.required_quantity then raise exception 'Task quantity has been filled'; end if;
  insert into public.task_assignments(campaign_task_id,tasker_id,reward_kobo,status)
  values(p_campaign_task_id,v_user,v_task.tasker_reward_kobo,'in_progress') returning id into v_id;
  return v_id;
exception when unique_violation then raise exception 'You have already accepted this task';
end; $$;

create or replace function public.submit_task_proof(p_assignment_id uuid,p_proof_text text,p_proof_url text default null)
returns void language plpgsql security definer set search_path = public as $$
begin
  update public.task_assignments set proof_text=nullif(trim(p_proof_text),''),proof_url=nullif(trim(p_proof_url),''),status='submitted',submitted_at=now(),updated_at=now()
  where id=p_assignment_id and tasker_id=auth.uid() and status='in_progress';
  if not found then raise exception 'Task assignment not found or cannot be submitted'; end if;
end; $$;

-- Campaign setup uses catalog pricing and a draft-only owner flow.
create or replace function public.create_campaign_draft(
  p_campaign_name text,p_budget_kobo bigint,p_starts_at timestamptz default null,
  p_ends_at timestamptz default null,p_targeting jsonb default '{}'::jsonb,p_requirements text default null
) returns uuid language plpgsql security definer set search_path = public as $$
declare v_id uuid;
begin
  if auth.uid() is null or not public.has_role(array['advertiser']::public.app_role[]) then raise exception 'Advertiser account required'; end if;
  if trim(coalesce(p_campaign_name,''))='' or p_budget_kobo<100000 then raise exception 'Campaign name and minimum ₦1,000 budget are required'; end if;
  if p_ends_at is not null and p_starts_at is not null and p_ends_at<=p_starts_at then raise exception 'End date must be after start date'; end if;
  insert into public.campaigns(advertiser_id,campaign_name,budget_kobo,status,starts_at,ends_at,targeting,additional_requirements)
  values(auth.uid(),trim(p_campaign_name),p_budget_kobo,'draft',p_starts_at,p_ends_at,coalesce(p_targeting,'{}'::jsonb),p_requirements) returning id into v_id;
  return v_id;
end; $$;

create or replace function public.add_campaign_task(
  p_campaign_id uuid,p_catalog_task_id uuid,p_required_quantity integer,p_destination_url text,p_task_instructions text
) returns uuid language plpgsql security definer set search_path = public as $$
declare v_campaign public.campaigns; v_catalog public.task_catalog; v_id uuid;
begin
  select * into v_campaign from public.campaigns where id=p_campaign_id and advertiser_id=auth.uid() for update;
  if not found or v_campaign.status<>'draft' then raise exception 'Only your draft campaigns can be edited'; end if;
  select * into v_catalog from public.task_catalog where id=p_catalog_task_id and active=true;
  if not found then raise exception 'Selected task type is unavailable'; end if;
  if v_catalog.tasker_reward_kobo<=0 then raise exception 'Tasker reward is awaiting administrator configuration'; end if;
  if p_required_quantity<1 then raise exception 'Quantity must be at least one'; end if;
  insert into public.campaign_tasks(campaign_id,catalog_task_id,title,task_instructions,destination_url,required_quantity,advertiser_unit_price_kobo,tasker_reward_kobo,status)
  values(p_campaign_id,p_catalog_task_id,v_catalog.title,p_task_instructions,p_destination_url,p_required_quantity,v_catalog.advertiser_price_kobo,v_catalog.tasker_reward_kobo,'draft') returning id into v_id;
  return v_id;
end; $$;

-- Payment fulfilment is idempotent. Call only after a server-side Paystack verification or signed webhook.
create or replace function public.fulfill_successful_payment(p_provider_reference text,p_provider_transaction_id text,p_raw_response jsonb)
returns uuid language plpgsql security definer set search_path = public as $$
declare v_payment public.payment_transactions; v_ledger uuid; v_subscription_plan uuid; v_campaign_id uuid;
begin
  select * into v_payment from public.payment_transactions where provider_reference=p_provider_reference for update;
  if not found then raise exception 'Payment reference not found'; end if;
  if v_payment.status='success' then return v_payment.id; end if;
  update public.payment_transactions set status='success',provider_transaction_id=p_provider_transaction_id,paid_at=now(),raw_response=p_raw_response,updated_at=now() where id=v_payment.id;
  if v_payment.purpose='wallet_funding' then
    v_ledger:=public.credit_wallet(v_payment.user_id,'task',v_payment.amount_kobo,'wallet_funding','payment',v_payment.id,'paystack-wallet:'||v_payment.provider_reference,'Wallet funded through Paystack',null);
  elsif v_payment.purpose='campaign' then
    update public.campaigns set status='pending_review',updated_at=now() where id=v_payment.related_id and advertiser_id=v_payment.user_id;
    update public.campaign_orders set payment_status='success' where campaign_id=v_payment.related_id;
  elsif v_payment.purpose='subscription' then
    select plan_id into v_subscription_plan from public.user_subscriptions where id=v_payment.related_id and user_id=v_payment.user_id;
    update public.user_subscriptions set status='active',starts_at=now(),ends_at=now()+interval '1 month',updated_at=now() where id=v_payment.related_id and user_id=v_payment.user_id;
    perform public.qualify_referral(v_payment.user_id) where exists(select 1 from public.referrals where referred_user_id=v_payment.user_id and status='pending');
  end if;
  return v_payment.id;
end; $$;

-- Withdrawal idempotency and weekly limit are checked while holding the wallet row lock.
create or replace function public.request_withdrawal(p_wallet_type public.wallet_type,p_amount_kobo bigint,p_bank_account_id uuid,p_idempotency_key text)
returns uuid language plpgsql security definer set search_path = public as $$
declare v_user uuid:=auth.uid(); v_bank public.bank_accounts; v_wallet public.wallets; v_id uuid; v_reference text; v_day int; v_scheduled date; v_min bigint;
begin
  if v_user is null then raise exception 'Authentication required'; end if;
  if p_amount_kobo<=0 or coalesce(trim(p_idempotency_key),'')='' then raise exception 'Valid amount and request key are required'; end if;
  select id into v_id from public.withdrawal_requests where payout_reference=p_idempotency_key or (user_id=v_user and requested_at>=date_trunc('week',now()) and requested_at<date_trunc('week',now())+interval '7 days');
  if v_id is not null then raise exception 'A withdrawal has already been triggered this week or this request was already submitted'; end if;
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
  insert into public.withdrawal_requests(payout_reference,user_id,wallet_type,bank_account_id,amount_kobo,status,scheduled_for)
  values(v_reference,v_user,p_wallet_type,p_bank_account_id,p_amount_kobo,'pending',v_scheduled) returning id into v_id;
  insert into public.wallet_ledger(wallet_id,user_id,wallet_type,direction,amount_kobo,balance_after_kobo,transaction_type,reference_type,reference_id,idempotency_key,description)
  values(v_wallet.id,v_user,p_wallet_type,'debit',p_amount_kobo,v_wallet.balance_kobo,'withdrawal_reserve','withdrawal',v_id,'withdrawal:'||v_id::text,'Withdrawal request reserved pending payout');
  return v_id;
end; $$;

-- Lock down client-controlled mutations. Workflow functions are the only route for financial/task state changes.
revoke insert,update,delete on public.user_roles from authenticated;
revoke insert,update,delete on public.wallets from authenticated;
revoke insert,update,delete on public.wallet_ledger from authenticated;
revoke insert,update,delete on public.earnings from authenticated;
revoke insert,update,delete on public.withdrawal_requests from authenticated;
revoke insert,update,delete on public.payment_transactions from authenticated;
revoke insert,update,delete on public.payment_webhook_events from authenticated;
revoke insert,update,delete on public.refunds from authenticated;
revoke insert,update,delete on public.task_assignments from authenticated;
revoke update,delete on public.campaigns from authenticated;
revoke insert,update,delete on public.campaign_tasks from authenticated;
revoke insert,update,delete on public.bank_accounts from authenticated;
revoke update on public.profiles from authenticated;
grant update(full_name,phone,avatar_url) on public.profiles to authenticated;

-- Service role is used only in server routes for trusted payment and account workflows.
grant execute on function public.credit_wallet(uuid,public.wallet_type,bigint,text,text,uuid,text,text,uuid) to service_role;
grant execute on function public.debit_wallet(uuid,public.wallet_type,bigint,text,text,uuid,text,text,uuid) to service_role;
grant execute on function public.fulfill_successful_payment(text,text,jsonb) to service_role;
grant execute on function public.create_campaign_draft(text,bigint,timestamptz,timestamptz,jsonb,text) to authenticated;
grant execute on function public.add_campaign_task(uuid,uuid,integer,text,text) to authenticated;
grant execute on function public.accept_campaign_task(uuid) to authenticated;
grant execute on function public.submit_task_proof(uuid,text,text) to authenticated;

commit;
