begin;

-- Give Taskers a clear message when they have not created a transaction PIN.
-- Keep verification and withdrawal in the same security-definer transaction.
create or replace function public.request_withdrawal(
  p_wallet_type public.wallet_type,
  p_amount_kobo bigint,
  p_bank_account_id uuid,
  p_idempotency_key text,
  p_transaction_pin text
) returns uuid
language plpgsql
security definer
set search_path=public
as $$
declare
  v_user uuid:=auth.uid();
  v_min bigint:=0;
  v_plan_code text;
  v_request_id uuid;
  v_pin_exists boolean;
begin
  if v_user is null then raise exception 'Authentication required'; end if;
  select exists(select 1 from public.user_transaction_security where user_id=v_user) into v_pin_exists;
  if not v_pin_exists then
    raise exception 'You have not created a transaction PIN yet. Please create one in Settings.';
  end if;
  if not public.verify_transaction_pin(p_transaction_pin) then
    raise exception 'Incorrect transaction PIN. Please try again.';
  end if;
  if p_wallet_type='task' then
    select sp.code into v_plan_code
    from public.user_subscriptions us
    join public.subscription_plans sp on sp.id=us.plan_id
    where us.user_id=v_user and us.status in ('active','expired','cancelled')
      and us.starts_at is not null
    order by coalesce(us.starts_at,us.created_at) desc,us.created_at desc
    limit 1;
    if v_plan_code='tasker_premium_monthly' then
      select (value#>>'{}')::bigint into v_min from public.platform_settings where key='task_withdrawal_premium_min_kobo';
      v_min:=coalesce(v_min,705000);
    else
      select (value#>>'{}')::bigint into v_min from public.platform_settings where key='task_withdrawal_starter_min_kobo';
      v_min:=coalesce(v_min,235000);
    end if;
    if p_amount_kobo<v_min then
      raise exception 'Your task-wallet withdrawal has not reached the minimum for your last successfully paid subscription plan.';
    end if;
  elsif p_wallet_type='affiliate' then
    null;
  else
    raise exception 'Select either your task wallet or affiliate wallet. Combined withdrawals are disabled.';
  end if;
  v_request_id:=public.request_withdrawal(p_wallet_type,p_amount_kobo,p_bank_account_id,p_idempotency_key);
  return v_request_id;
end;
$$;

revoke all on function public.request_withdrawal(public.wallet_type,bigint,uuid,text,text) from public,anon;
grant execute on function public.request_withdrawal(public.wallet_type,bigint,uuid,text,text) to authenticated;

commit;
