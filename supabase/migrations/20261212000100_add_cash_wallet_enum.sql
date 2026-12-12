-- Must run as its own migration before the migration that uses the new enum value.
alter type public.wallet_type add value if not exists 'cash';
