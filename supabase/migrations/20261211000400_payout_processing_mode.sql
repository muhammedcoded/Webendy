-- Keep withdrawal processing manual by default. Super Admin can switch to automatic
-- after live Paystack Transfers, recipient verification, funding and webhook tests pass.
insert into public.platform_settings(key,value,description)
values('payout_processing_mode','"manual"','manual or automatic Paystack transfer processing for scheduled withdrawals.')
on conflict(key) do nothing;
