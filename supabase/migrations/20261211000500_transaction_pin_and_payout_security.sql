-- Transaction PIN security for Webendy wallet and payout operations.
create extension if not exists pgcrypto;

create table if not exists public.user_transaction_security (
  user_id uuid primary key references auth.users(id) on delete cascade,
  pin_hash text not null,
  failed_attempts integer not null default 0,
  locked_until timestamptz,
  pin_updated_at timestamptz not null default now(),
  created_at timestamptz not null default now()
);
alter table public.user_transaction_security enable row level security;
revoke all on public.user_transaction_security from anon, authenticated;

create or replace function public.set_transaction_pin(p_new_pin text, p_old_pin text default null)
returns void language plpgsql security definer set search_path=public,extensions as $$
declare v_user uuid:=auth.uid(); v_hash text;
begin
  if v_user is null then raise exception 'Authentication required'; end if;
  if p_new_pin !~ '^[0-9]{6}$' then raise exception 'Transaction PIN must contain exactly six digits'; end if;
  if p_new_pin in ('000000','111111','222222','333333','444444','555555','666666','777777','888888','999999','123456','654321') then raise exception 'Choose a less predictable transaction PIN'; end if;
  select pin_hash into v_hash from public.user_transaction_security where user_id=v_user for update;
  if found and (p_old_pin is null or not public.verify_transaction_pin(p_old_pin)) then
    raise exception 'Your current transaction PIN is incorrect';
  end if;
  insert into public.user_transaction_security(user_id,pin_hash,failed_attempts,locked_until,pin_updated_at)
  values(v_user,crypt(p_new_pin,gen_salt('bf')),0,null,now())
  on conflict(user_id) do update set pin_hash=excluded.pin_hash,failed_attempts=0,locked_until=null,pin_updated_at=now();
end; $$;

create or replace function public.verify_transaction_pin(p_pin text)
returns boolean language plpgsql security definer set search_path=public,extensions as $$
declare v_user uuid:=auth.uid(); v_hash text; v_failed integer; v_locked timestamptz;
begin
  if v_user is null then raise exception 'Authentication required'; end if;
  select pin_hash,failed_attempts,locked_until into v_hash,v_failed,v_locked
  from public.user_transaction_security where user_id=v_user for update;
  if not found then return false; end if;
  if v_locked is not null and v_locked>now() then return false; end if;
  if p_pin is null or p_pin !~ '^[0-9]{6}$' or crypt(p_pin,v_hash)<>v_hash then
    v_failed:=coalesce(v_failed,0)+1;
    update public.user_transaction_security
      set failed_attempts=v_failed,locked_until=case when v_failed>=5 then now()+interval '15 minutes' else null end
      where user_id=v_user;
    return false;
  end if;
  update public.user_transaction_security set failed_attempts=0,locked_until=null where user_id=v_user;
  return true;
end; $$;

revoke all on function public.set_transaction_pin(text,text) from public, anon;
revoke all on function public.verify_transaction_pin(text) from public, anon;
grant execute on function public.set_transaction_pin(text,text) to authenticated;
grant execute on function public.verify_transaction_pin(text) to authenticated;

-- Remove direct access to the legacy four-argument payout RPC. The five-argument
-- wrapper verifies the transaction PIN before delegating to the existing locked,
-- balance-checked withdrawal implementation.
revoke all on function public.request_withdrawal(public.wallet_type,bigint,uuid,text) from public,anon,authenticated;
create or replace function public.request_withdrawal(
  p_wallet_type public.wallet_type,
  p_amount_kobo bigint,
  p_bank_account_id uuid,
  p_idempotency_key text,
  p_transaction_pin text
) returns uuid language plpgsql security definer set search_path=public as $$
declare v_request_id uuid;
begin
  if auth.uid() is null then raise exception 'Authentication required'; end if;
  if not public.verify_transaction_pin(p_transaction_pin) then
    raise exception 'Transaction PIN is incorrect, not configured, or temporarily locked';
  end if;
  v_request_id:=public.request_withdrawal(p_wallet_type,p_amount_kobo,p_bank_account_id,p_idempotency_key);
  return v_request_id;
end; $$;
revoke all on function public.request_withdrawal(public.wallet_type,bigint,uuid,text,text) from public,anon;
grant execute on function public.request_withdrawal(public.wallet_type,bigint,uuid,text,text) to authenticated;
