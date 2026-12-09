-- Align Tasker Premium with the confirmed Webendy subscription price.
-- Currency amounts are stored in kobo: ₦15,000 = 1,500,000 kobo.
update public.subscription_plans
set name = 'Tasker Premium',
    amount_kobo = 1500000
where code = 'tasker_premium_monthly';

insert into public.platform_settings(key, value, description)
values ('tasker_premium_monthly_kobo', '1500000', 'Premium membership: ₦15,000 monthly.')
on conflict (key) do update
set value = excluded.value,
    description = excluded.description;

update public.subscription_plans
set name = 'Tasker Starter'
where code = 'tasker_starter_monthly';
