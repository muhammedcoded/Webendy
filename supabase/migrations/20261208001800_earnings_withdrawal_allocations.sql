begin;

alter table public.earnings add column if not exists remaining_amount_kobo bigint not null default 0 check(remaining_amount_kobo>=0);
update public.earnings set remaining_amount_kobo=amount_kobo where remaining_amount_kobo=0 and status in ('available','processing');
alter table public.earnings drop constraint if exists earnings_status_check;
alter table public.earnings add constraint earnings_status_check check(status in ('pending','available','processing','paid','reversed'));

create table if not exists public.withdrawal_earning_allocations(
 id uuid primary key default gen_random_uuid(),
 withdrawal_id uuid not null references public.withdrawal_requests(id) on delete cascade,
 earning_id uuid not null references public.earnings(id),
 wallet_type public.wallet_type not null check(wallet_type in ('task','affiliate')),
 amount_kobo bigint not null check(amount_kobo>0),
 status text not null default 'pending' check(status in ('pending','paid','reversed')),
 created_at timestamptz not null default now(),
 unique(withdrawal_id,earning_id)
);
alter table public.withdrawal_earning_allocations enable row level security;
create policy withdrawal_allocations_finance_or_owner on public.withdrawal_earning_allocations for select using(exists(select 1 from public.withdrawal_requests w where w.id=withdrawal_id and (w.user_id=auth.uid() or public.has_role(array['finance_admin','super_admin','manager']::public.app_role[]))));
grant select on public.withdrawal_earning_allocations to authenticated;

create or replace function public.allocate_withdrawal_earnings(p_withdrawal_id uuid,p_user_id uuid,p_wallet_type public.wallet_type,p_amount_kobo bigint)
returns void language plpgsql security definer set search_path = public as $$
declare v_earning record; v_remaining bigint:=p_amount_kobo; v_alloc bigint;
begin
  for v_earning in select id,remaining_amount_kobo from public.earnings where user_id=p_user_id and wallet_type=p_wallet_type and remaining_amount_kobo>0 and status in ('available','processing') order by created_at,id for update loop
    exit when v_remaining<=0;
    v_alloc:=least(v_remaining,v_earning.remaining_amount_kobo);
    insert into public.withdrawal_earning_allocations(withdrawal_id,earning_id,wallet_type,amount_kobo,status)
    values(p_withdrawal_id,v_earning.id,p_wallet_type,v_alloc,'pending') on conflict(withdrawal_id,earning_id) do nothing;
    update public.earnings set remaining_amount_kobo=remaining_amount_kobo-v_alloc,status=case when remaining_amount_kobo-v_alloc=0 then 'processing' else 'available' end where id=v_earning.id;
    v_remaining:=v_remaining-v_alloc;
  end loop;
end; $$;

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
  insert into public.earnings(user_id,wallet_type,source_type,source_id,amount_kobo,remaining_amount_kobo,status,approved_by,approved_at,ledger_id)
  values(v_referral.referrer_id,'affiliate','affiliate',v_referral.id,coalesce(v_reward,200000),coalesce(v_reward,200000),'available',auth.uid(),now(),v_ledger)
  on conflict(source_type,source_id,user_id) do update set status='available',remaining_amount_kobo=excluded.remaining_amount_kobo,ledger_id=excluded.ledger_id;
  return v_ledger;
end; $$;

create or replace function public.approve_task_submission(p_assignment_id uuid,p_reviewer_note text default null)
returns uuid language plpgsql security definer set search_path = public as $$
declare v_assignment public.task_assignments; v_ledger_id uuid; v_unit_price bigint;
begin
  if not public.has_role(array['super_admin','manager','support_admin']::public.app_role[]) then raise exception 'Not authorised to approve task submissions'; end if;
  select * into v_assignment from public.task_assignments where id=p_assignment_id for update;
  if not found then raise exception 'Task submission not found'; end if;
  if v_assignment.status='approved' then select ledger_id into v_ledger_id from public.earnings where source_type='task' and source_id=p_assignment_id and user_id=v_assignment.tasker_id; return v_ledger_id; end if;
  if v_assignment.status not in ('submitted','under_review') then raise exception 'Submission is not awaiting review'; end if;
  select advertiser_unit_price_kobo into v_unit_price from public.campaign_tasks where id=v_assignment.campaign_task_id;
  update public.task_assignments set status='approved',reviewed_at=now(),reviewed_by=auth.uid(),reviewer_note=p_reviewer_note,updated_at=now() where id=p_assignment_id;
  v_ledger_id:=public.credit_wallet(v_assignment.tasker_id,'task',v_assignment.reward_kobo,'task_reward','task_assignment',p_assignment_id,'task-reward:'||p_assignment_id::text,'Approved task reward',auth.uid());
  insert into public.earnings(user_id,wallet_type,source_type,source_id,amount_kobo,remaining_amount_kobo,status,approved_by,approved_at,ledger_id)
  values(v_assignment.tasker_id,'task','task',p_assignment_id,v_assignment.reward_kobo,v_assignment.reward_kobo,'available',auth.uid(),now(),v_ledger_id)
  on conflict(source_type,source_id,user_id) do update set status='available',remaining_amount_kobo=excluded.remaining_amount_kobo,ledger_id=excluded.ledger_id;
  update public.campaign_tasks set approved_quantity=approved_quantity+1,updated_at=now() where id=v_assignment.campaign_task_id;
  update public.campaigns c set approved_actions=approved_actions+1,spent_kobo=spent_kobo+coalesce(v_unit_price,0),updated_at=now() from public.campaign_tasks ct where ct.id=v_assignment.campaign_task_id and c.id=ct.campaign_id;
  insert into public.campaign_daily_metrics(campaign_id,metric_date,approved_actions,advertiser_spend_kobo) select ct.campaign_id,current_date,1,coalesce(v_unit_price,0) from public.campaign_tasks ct where ct.id=v_assignment.campaign_task_id
  on conflict(campaign_id,metric_date) do update set approved_actions=public.campaign_daily_metrics.approved_actions+1,advertiser_spend_kobo=public.campaign_daily_metrics.advertiser_spend_kobo+excluded.advertiser_spend_kobo;
  insert into public.audit_logs(actor_id,action,entity_type,entity_id,after_data) values(auth.uid(),'task_submission_approved','task_assignment',p_assignment_id::text,jsonb_build_object('tasker_id',v_assignment.tasker_id,'reward_kobo',v_assignment.reward_kobo,'ledger_id',v_ledger_id));
  return v_ledger_id;
end; $$;

create or replace function public.request_withdrawal(p_wallet_type public.wallet_type,p_amount_kobo bigint,p_bank_account_id uuid,p_idempotency_key text)
returns uuid language plpgsql security definer set search_path = public as $$
declare v_user uuid:=auth.uid(); v_bank public.bank_accounts; v_task_wallet public.wallets; v_aff_wallet public.wallets; v_id uuid; v_reference text; v_day int; v_today date; v_week_start timestamptz; v_scheduled date; v_min bigint; v_task_amount bigint:=0; v_affiliate_amount bigint:=0; v_total bigint:=0;
begin
  if v_user is null then raise exception 'Authentication required'; end if;
  if p_amount_kobo<=0 or coalesce(trim(p_idempotency_key),'')='' then raise exception 'Valid amount and request key are required'; end if;
  perform 1 from public.profiles where id=v_user for update;
  select id into v_id from public.withdrawal_requests where request_key=p_idempotency_key;
  if v_id is not null then return v_id; end if;
  v_today:=(now() at time zone 'Africa/Lagos')::date;v_week_start:=date_trunc('week',now() at time zone 'Africa/Lagos') at time zone 'Africa/Lagos';
  if exists(select 1 from public.withdrawal_requests where user_id=v_user and requested_at>=v_week_start and requested_at<v_week_start+interval '7 days') then raise exception 'Only one withdrawal request is allowed per weekly cycle'; end if;
  select * into v_bank from public.bank_accounts where id=p_bank_account_id and user_id=v_user and verification_status='verified';if not found then raise exception 'Select a verified bank account';end if;
  select * into v_task_wallet from public.wallets where user_id=v_user and wallet_type='task' for update;select * into v_aff_wallet from public.wallets where user_id=v_user and wallet_type='affiliate' for update;
  if p_wallet_type='affiliate' then select (value#>>'{}')::bigint into v_min from public.platform_settings where key='affiliate_min_withdrawal_kobo';if p_amount_kobo<coalesce(v_min,600000) then raise exception 'Affiliate withdrawal minimum is ₦6,000';end if;v_affiliate_amount:=p_amount_kobo;if coalesce(v_aff_wallet.balance_kobo,0)<v_affiliate_amount then raise exception 'Insufficient affiliate wallet balance';end if;
  elsif p_wallet_type='task' then v_task_amount:=p_amount_kobo;if coalesce(v_task_wallet.balance_kobo,0)<v_task_amount then raise exception 'Insufficient task wallet balance';end if;
  elsif p_wallet_type='combined' then v_total:=coalesce(v_task_wallet.balance_kobo,0)+coalesce(v_aff_wallet.balance_kobo,0);if v_total<p_amount_kobo then raise exception 'Combined withdrawal exceeds your available task and affiliate wallet balances';end if;v_task_amount:=least(coalesce(v_task_wallet.balance_kobo,0),p_amount_kobo);v_affiliate_amount:=p_amount_kobo-v_task_amount;
  else raise exception 'Unsupported withdrawal wallet type';end if;
  v_day:=extract(isodow from v_today);if p_wallet_type='affiliate' then v_scheduled:=v_today+case when v_day<=2 then 2-v_day else 9-v_day end;else v_scheduled:=v_today+case when v_day<=5 then 5-v_day else 12-v_day end;end if;
  v_reference:='WD-'||to_char(now(),'YYMMDD')||'-'||upper(substr(replace(gen_random_uuid()::text,'-',''),1,8));
  if v_task_amount>0 then update public.wallets set balance_kobo=balance_kobo-v_task_amount,updated_at=now() where id=v_task_wallet.id returning * into v_task_wallet;insert into public.wallet_ledger(wallet_id,user_id,wallet_type,direction,amount_kobo,balance_after_kobo,transaction_type,reference_type,idempotency_key,description) values(v_task_wallet.id,v_user,'task','debit',v_task_amount,v_task_wallet.balance_kobo,'withdrawal_reserve','withdrawal','withdrawal-task:'||p_idempotency_key,'Task wallet reserved for payout');end if;
  if v_affiliate_amount>0 then update public.wallets set balance_kobo=balance_kobo-v_affiliate_amount,updated_at=now() where id=v_aff_wallet.id returning * into v_aff_wallet;insert into public.wallet_ledger(wallet_id,user_id,wallet_type,direction,amount_kobo,balance_after_kobo,transaction_type,reference_type,idempotency_key,description) values(v_aff_wallet.id,v_user,'affiliate','debit',v_affiliate_amount,v_aff_wallet.balance_kobo,'withdrawal_reserve','withdrawal','withdrawal-affiliate:'||p_idempotency_key,'Affiliate wallet reserved for payout');end if;
  insert into public.withdrawal_requests(payout_reference,request_key,user_id,wallet_type,bank_account_id,amount_kobo,task_amount_kobo,affiliate_amount_kobo,status,scheduled_for) values(v_reference,p_idempotency_key,v_user,p_wallet_type,p_bank_account_id,p_amount_kobo,v_task_amount,v_affiliate_amount,'pending',v_scheduled) returning id into v_id;
  update public.wallet_ledger set reference_id=v_id where idempotency_key in ('withdrawal-task:'||p_idempotency_key,'withdrawal-affiliate:'||p_idempotency_key);
  if v_task_amount>0 then perform public.allocate_withdrawal_earnings(v_id,v_user,'task',v_task_amount);end if;
  if v_affiliate_amount>0 then perform public.allocate_withdrawal_earnings(v_id,v_user,'affiliate',v_affiliate_amount);end if;
  return v_id;
end; $$;

create or replace function public.update_withdrawal_status(p_withdrawal_id uuid,p_status public.payout_status,p_transfer_reference text default null,p_failure_reason text default null)
returns void language plpgsql security definer set search_path = public as $$
declare v_request public.withdrawal_requests; v_task_wallet public.wallets; v_aff_wallet public.wallets; v_alloc record;
begin
  if auth.uid() is not null and not public.has_role(array['finance_admin','super_admin']::public.app_role[]) then raise exception 'Not authorised to process payouts';end if;
  select * into v_request from public.withdrawal_requests where id=p_withdrawal_id for update;if not found then raise exception 'Payout request not found';end if;
  if v_request.status=p_status then return;end if;if v_request.status in ('paid','failed','cancelled','rejected') then raise exception 'This payout is already closed';end if;
  if p_status='paid' and coalesce(trim(p_transfer_reference),'')='' then raise exception 'A verified bank transfer reference is required before marking paid';end if;
  if p_status in ('failed','cancelled','rejected') then
    if v_request.task_amount_kobo>0 then select * into v_task_wallet from public.wallets where user_id=v_request.user_id and wallet_type='task' for update;update public.wallets set balance_kobo=balance_kobo+v_request.task_amount_kobo,updated_at=now() where id=v_task_wallet.id returning * into v_task_wallet;insert into public.wallet_ledger(wallet_id,user_id,wallet_type,direction,amount_kobo,balance_after_kobo,transaction_type,reference_type,reference_id,idempotency_key,description,created_by) values(v_task_wallet.id,v_request.user_id,'task','credit',v_request.task_amount_kobo,v_task_wallet.balance_kobo,'withdrawal_reversal','withdrawal',v_request.id,'withdrawal-reversal-task:'||v_request.id::text,'Task funds returned after payout failure',auth.uid()) on conflict(idempotency_key) do nothing;end if;
    if v_request.affiliate_amount_kobo>0 then select * into v_aff_wallet from public.wallets where user_id=v_request.user_id and wallet_type='affiliate' for update;update public.wallets set balance_kobo=balance_kobo+v_request.affiliate_amount_kobo,updated_at=now() where id=v_aff_wallet.id returning * into v_aff_wallet;insert into public.wallet_ledger(wallet_id,user_id,wallet_type,direction,amount_kobo,balance_after_kobo,transaction_type,reference_type,reference_id,idempotency_key,description,created_by) values(v_aff_wallet.id,v_request.user_id,'affiliate','credit',v_request.affiliate_amount_kobo,v_aff_wallet.balance_kobo,'withdrawal_reversal','withdrawal',v_request.id,'withdrawal-reversal-affiliate:'||v_request.id::text,'Affiliate funds returned after payout failure',auth.uid()) on conflict(idempotency_key) do nothing;end if;
    for v_alloc in select * from public.withdrawal_earning_allocations where withdrawal_id=v_request.id and status='pending' for update loop
      update public.earnings set remaining_amount_kobo=remaining_amount_kobo+v_alloc.amount_kobo,status='available' where id=v_alloc.earning_id;
      update public.withdrawal_earning_allocations set status='reversed' where id=v_alloc.id;
    end loop;
  elsif p_status='paid' then
    update public.withdrawal_earning_allocations set status='paid' where withdrawal_id=v_request.id and status='pending';
    update public.earnings e set status=case when e.remaining_amount_kobo>0 then 'available' when exists(select 1 from public.withdrawal_earning_allocations a where a.earning_id=e.id and a.status='pending') then 'processing' else 'paid' end where exists(select 1 from public.withdrawal_earning_allocations a where a.earning_id=e.id and a.withdrawal_id=v_request.id);
  end if;
  update public.withdrawal_requests set status=p_status,transfer_reference=coalesce(p_transfer_reference,transfer_reference),failure_reason=p_failure_reason,processed_at=case when p_status in ('paid','failed','cancelled','rejected') then now() else processed_at end,processed_by=auth.uid(),updated_at=now() where id=p_withdrawal_id;
  insert into public.audit_logs(actor_id,action,entity_type,entity_id,after_data) values(auth.uid(),'payout_status_updated','withdrawal_request',p_withdrawal_id::text,jsonb_build_object('status',p_status,'transfer_reference',p_transfer_reference,'failure_reason',p_failure_reason));
end; $$;

create or replace function public.reverse_paid_withdrawal(p_payout_reference text,p_reason text)
returns void language plpgsql security definer set search_path = public as $$
declare v_request public.withdrawal_requests; v_task_wallet public.wallets; v_aff_wallet public.wallets; v_alloc record;
begin
  select * into v_request from public.withdrawal_requests where payout_reference=p_payout_reference for update;if not found then raise exception 'Payout reference not found';end if;if v_request.status='failed' then return;end if;if v_request.status<>'paid' then raise exception 'Only a paid payout can be reversed';end if;
  if v_request.task_amount_kobo>0 then select * into v_task_wallet from public.wallets where user_id=v_request.user_id and wallet_type='task' for update;update public.wallets set balance_kobo=balance_kobo+v_request.task_amount_kobo,updated_at=now() where id=v_task_wallet.id returning * into v_task_wallet;insert into public.wallet_ledger(wallet_id,user_id,wallet_type,direction,amount_kobo,balance_after_kobo,transaction_type,reference_type,reference_id,idempotency_key,description) values(v_task_wallet.id,v_request.user_id,'task','credit',v_request.task_amount_kobo,v_task_wallet.balance_kobo,'withdrawal_reversal','withdrawal',v_request.id,'withdrawal-reversed-task:'||v_request.id::text,'Task payout returned by bank: '||coalesce(p_reason,'reversed')) on conflict(idempotency_key) do nothing;end if;
  if v_request.affiliate_amount_kobo>0 then select * into v_aff_wallet from public.wallets where user_id=v_request.user_id and wallet_type='affiliate' for update;update public.wallets set balance_kobo=balance_kobo+v_request.affiliate_amount_kobo,updated_at=now() where id=v_aff_wallet.id returning * into v_aff_wallet;insert into public.wallet_ledger(wallet_id,user_id,wallet_type,direction,amount_kobo,balance_after_kobo,transaction_type,reference_type,reference_id,idempotency_key,description) values(v_aff_wallet.id,v_request.user_id,'affiliate','credit',v_request.affiliate_amount_kobo,v_aff_wallet.balance_kobo,'withdrawal_reversal','withdrawal',v_request.id,'withdrawal-reversed-affiliate:'||v_request.id::text,'Affiliate payout returned by bank: '||coalesce(p_reason,'reversed')) on conflict(idempotency_key) do nothing;end if;
  for v_alloc in select * from public.withdrawal_earning_allocations where withdrawal_id=v_request.id and status='paid' for update loop
    update public.earnings set remaining_amount_kobo=remaining_amount_kobo+v_alloc.amount_kobo,status='available' where id=v_alloc.earning_id;
    update public.withdrawal_earning_allocations set status='reversed' where id=v_alloc.id;
  end loop;
  update public.withdrawal_requests set status='failed',failure_reason=coalesce(p_reason,'Transfer reversed by payment provider'),updated_at=now(),processed_at=now() where id=v_request.id;
  insert into public.audit_logs(actor_id,action,entity_type,entity_id,after_data) values(null,'payout_transfer_reversed','withdrawal_request',v_request.id::text,jsonb_build_object('payout_reference',p_payout_reference,'reason',p_reason));
end; $$;

revoke all on function public.allocate_withdrawal_earnings(uuid,uuid,public.wallet_type,bigint) from public,anon,authenticated;
grant execute on function public.request_withdrawal(public.wallet_type,bigint,uuid,text) to authenticated;
grant execute on function public.update_withdrawal_status(uuid,public.payout_status,text,text) to authenticated,service_role;
grant execute on function public.reverse_paid_withdrawal(text,text) to service_role;
commit;
