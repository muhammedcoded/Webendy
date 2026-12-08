begin;
alter type public.wallet_type add value if not exists 'advertiser';
alter type public.wallet_type add value if not exists 'combined';
alter table public.payment_transactions add column if not exists funding_wallet_type text not null default 'task' check(funding_wallet_type in ('task','advertiser'));
commit;
