-- Run only after you have created and verified your own account through /signup.
-- Replace the email below with the exact email address you registered.
-- This grants the first Super Admin role. Keep this SQL private and execute it once.
begin;
do $$
declare target_email text := lower('REPLACE_WITH_YOUR_ADMIN_EMAIL'); target_user uuid;
begin
  select id into target_user from auth.users where lower(email)=target_email;
  if target_user is null then raise exception 'No Auth user found for %. Create and verify this account first.', target_email; end if;
  update public.profiles set primary_role='super_admin',account_status='active',email_verified_at=coalesce(email_verified_at,now()) where id=target_user;
  insert into public.user_roles(user_id,role) values(target_user,'super_admin') on conflict(user_id,role) do nothing;
end $$;
commit;

-- To add a Finance Admin later, replace the email below and run this separately:
-- begin;
-- do $$ declare target_email text := lower('finance-admin@yourdomain.com'); target_user uuid;
-- begin
--   select id into target_user from auth.users where lower(email)=target_email;
--   if target_user is null then raise exception 'Create and verify this account first'; end if;
--   update public.profiles set primary_role='finance_admin',account_status='active' where id=target_user;
--   insert into public.user_roles(user_id,role) values(target_user,'finance_admin') on conflict(user_id,role) do nothing;
-- end $$;
-- commit;
