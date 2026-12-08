begin;

create or replace function public.notify_task_assignment_change()
returns trigger language plpgsql security definer set search_path = public as $$
begin
  if new.status='approved' and old.status is distinct from new.status then
    insert into public.notifications(user_id,title,body,category) values(new.tasker_id,'Task approved','Your task submission was approved. ₦'||to_char(new.reward_kobo/100.0,'FM999,999,990.00')||' has been credited to your task wallet.','task');
  elsif new.status='rejected' and old.status is distinct from new.status then
    insert into public.notifications(user_id,title,body,category) values(new.tasker_id,'Task submission needs attention',coalesce(new.reviewer_note,'Your submission was not approved. Review the task requirements and try again.'),'task');
  end if;
  return new;
end; $$;
create trigger trg_notify_task_assignment_change after update of status on public.task_assignments for each row execute function public.notify_task_assignment_change();

create or replace function public.notify_withdrawal_change()
returns trigger language plpgsql security definer set search_path = public as $$
begin
  if new.status is distinct from old.status then
    if new.status='paid' then insert into public.notifications(user_id,title,body,category) values(new.user_id,'Withdrawal paid','Your payout of ₦'||to_char(new.amount_kobo/100.0,'FM999,999,990.00')||' has been marked paid. Reference: '||coalesce(new.transfer_reference,new.payout_reference),'payout');
    elsif new.status in ('failed','rejected','cancelled') then insert into public.notifications(user_id,title,body,category) values(new.user_id,'Withdrawal update','Your withdrawal request '||new.payout_reference||' was '||new.status||'. '||coalesce(new.failure_reason,''),'payout');
    elsif new.status='processing' then insert into public.notifications(user_id,title,body,category) values(new.user_id,'Withdrawal processing','Your withdrawal request '||new.payout_reference||' is being processed.','payout');end if;
  end if;
  return new;
end; $$;
create trigger trg_notify_withdrawal_change after update of status on public.withdrawal_requests for each row execute function public.notify_withdrawal_change();

create or replace function public.notify_campaign_change()
returns trigger language plpgsql security definer set search_path = public as $$
begin
  if new.status is distinct from old.status then
    if new.status in ('running','scheduled') then insert into public.notifications(user_id,title,body,category) values(new.advertiser_id,'Campaign approved','Your campaign "'||new.campaign_name||'" has been approved and is '||new.status||'.','campaign');
    elsif new.status='rejected' then insert into public.notifications(user_id,title,body,category) values(new.advertiser_id,'Campaign rejected','Your campaign "'||new.campaign_name||'" was rejected. Please review the campaign details or contact support.','campaign');
    end if;
  end if;
  return new;
end; $$;
create trigger trg_notify_campaign_change after update of status on public.campaigns for each row execute function public.notify_campaign_change();

create or replace function public.notify_payment_success()
returns trigger language plpgsql security definer set search_path = public as $$
begin
  if new.status='success' and old.status is distinct from new.status then
    if new.purpose='subscription' then insert into public.notifications(user_id,title,body,category) values(new.user_id,'Tasker subscription active','Your Webendy Tasker subscription is active. You can now accept eligible tasks.','subscription');
    elsif new.purpose='campaign' then insert into public.notifications(user_id,title,body,category) values(new.user_id,'Campaign payment received','Your campaign payment has been received. The campaign is awaiting review.','payment');
    elsif new.purpose='wallet_funding' then insert into public.notifications(user_id,title,body,category) values(new.user_id,'Wallet funded','Your wallet funding of ₦'||to_char(new.amount_kobo/100.0,'FM999,999,990.00')||' was successful.','payment');
    end if;
  end if;
  return new;
end; $$;
create trigger trg_notify_payment_success after update of status on public.payment_transactions for each row execute function public.notify_payment_success();

create or replace function public.notify_referral_reward()
returns trigger language plpgsql security definer set search_path = public as $$
begin
  if new.status='rewarded' and old.status is distinct from new.status then
    insert into public.notifications(user_id,title,body,category) values(new.referrer_id,'Referral reward earned','Your referral qualified. The affiliate reward has been credited to your affiliate wallet.','affiliate');
  end if;
  return new;
end; $$;
create trigger trg_notify_referral_reward after update of status on public.referrals for each row execute function public.notify_referral_reward();

create or replace function public.notify_support_reply()
returns trigger language plpgsql security definer set search_path = public as $$
declare v_ticket public.support_tickets;
begin
  select * into v_ticket from public.support_tickets where id=new.ticket_id;
  if found and new.sender_id<>v_ticket.user_id then
    insert into public.notifications(user_id,title,body,category) values(v_ticket.user_id,'Support replied','Webendy support replied to ticket '||v_ticket.ticket_number||'.','support');
  end if;
  return new;
end; $$;
create trigger trg_notify_support_reply after insert on public.support_messages for each row execute function public.notify_support_reply();

commit;
