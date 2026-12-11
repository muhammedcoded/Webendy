begin;

-- Editorial fields used by the publishing workspace.
alter table public.news_posts add column if not exists tags text[] not null default '{}';
alter table public.news_posts add column if not exists is_featured boolean not null default false;
create index if not exists news_posts_published_featured_idx on public.news_posts(is_featured,published_at desc) where status='published';
drop policy if exists news_assets_staff_insert on storage.objects;
create policy news_assets_staff_insert on storage.objects for insert to authenticated
with check(bucket_id='news-assets' and public.has_role(array['super_admin','manager','support_admin','task_uploader']::public.app_role[]));
drop policy if exists news_assets_staff_update on storage.objects;
create policy news_assets_staff_update on storage.objects for update to authenticated
using(bucket_id='news-assets' and public.has_role(array['super_admin','manager','support_admin','task_uploader']::public.app_role[]))
with check(bucket_id='news-assets' and public.has_role(array['super_admin','manager','support_admin','task_uploader']::public.app_role[]));

-- Affiliate reward configuration: choose a fixed amount or a percentage of the referred account's qualifying subscription.
insert into public.platform_settings(key,value,description) values
 ('affiliate_reward_mode','"fixed"','Affiliate reward calculation mode: fixed or percentage.'),
 ('affiliate_reward_percentage_bps','1000','Affiliate reward percentage in basis points. 1000 means 10%.')
on conflict(key) do nothing;

-- Platform tasks expire 24 hours after creation. Expiry is enforced at claim time and by the scheduled cleanup.
alter table public.platform_tasks add column if not exists expires_at timestamptz;
update public.platform_tasks set expires_at=created_at+interval '24 hours' where expires_at is null;
alter table public.platform_tasks alter column expires_at set default (now()+interval '24 hours');
create index if not exists platform_tasks_expiry_idx on public.platform_tasks(expires_at) where status in ('active','draft','paused');

create or replace function public.set_platform_task_expiry()
returns trigger language plpgsql set search_path=public as $$
begin
 if tg_op='INSERT' then new.expires_at:=coalesce(new.expires_at,new.created_at+interval '24 hours'); end if;
 return new;
end; $$;
drop trigger if exists platform_task_expiry_on_insert on public.platform_tasks;
create trigger platform_task_expiry_on_insert before insert on public.platform_tasks
for each row execute function public.set_platform_task_expiry();

-- A database-side guard prevents accepting a task after its expiry, even through a stale browser session.
create or replace function public.guard_platform_task_assignment_expiry()
returns trigger language plpgsql security definer set search_path=public as $$
declare v_expiry timestamptz; v_status text;
begin
 select expires_at,status into v_expiry,v_status from public.platform_tasks where id=new.task_id for update;
 if v_status is null or v_status<>'active' or coalesce(v_expiry,now()+interval '24 hours')<=now() then
   raise exception 'This platform task has expired and is no longer available.';
 end if;
 return new;
end; $$;
drop trigger if exists platform_task_assignment_expiry_guard on public.platform_task_assignments;
create trigger platform_task_assignment_expiry_guard before insert on public.platform_task_assignments
for each row execute function public.guard_platform_task_assignment_expiry();

create or replace function public.expire_old_platform_tasks()
returns integer language plpgsql security definer set search_path=public as $$
declare v_deleted integer;
begin
 delete from public.platform_tasks where expires_at<=now();
 get diagnostics v_deleted=row_count;
 return v_deleted;
end; $$;
revoke all on function public.expire_old_platform_tasks() from public,anon,authenticated;
-- Supabase projects with pg_cron enabled will physically remove expired tasks every 15 minutes.
do $$
begin
 if exists(select 1 from pg_extension where extname='pg_cron') then
   perform cron.unschedule(jobid) from cron.job where jobname='webendy-expire-platform-tasks';
   perform cron.schedule('webendy-expire-platform-tasks','*/15 * * * *','select public.expire_old_platform_tasks();');
 end if;
exception when undefined_table or undefined_function then
 null;
end $$;

-- Restrict task management delete to the two authorised roles.
drop policy if exists platform_tasks_staff_delete on public.platform_tasks;
create policy platform_tasks_staff_delete on public.platform_tasks for delete to authenticated
using(public.has_role(array['super_admin','task_uploader']::public.app_role[]));


-- Read the reward mode and amount/percentage at qualification time so Super Admin changes take effect.
create or replace function public.qualify_referral(p_referred_user_id uuid)
returns uuid language plpgsql security definer set search_path=public as $$
declare
 v_referral public.referrals;
 v_reward bigint;
 v_mode text;
 v_bps bigint;
 v_subscription_amount bigint;
 v_ledger uuid;
begin
 if not public.has_role(array['finance_admin','super_admin','manager']::public.app_role[]) then raise exception 'Not authorised to qualify referrals'; end if;
 select * into v_referral from public.referrals where referred_user_id=p_referred_user_id for update;
 if not found then raise exception 'Referral not found'; end if;
 if v_referral.status='rewarded' then select id into v_ledger from public.wallet_ledger where idempotency_key='affiliate-referral:'||v_referral.id::text; return v_ledger; end if;
 select coalesce((value#>>'{}')::text,'fixed') into v_mode from public.platform_settings where key='affiliate_reward_mode';
 if coalesce(v_mode,'fixed')='percentage' then
   select coalesce((value#>>'{}')::bigint,1000) into v_bps from public.platform_settings where key='affiliate_reward_percentage_bps';
   select amount_kobo into v_subscription_amount from public.user_subscriptions
    where user_id=p_referred_user_id and status='active' and (ends_at is null or ends_at>now())
    order by created_at desc limit 1;
   if coalesce(v_subscription_amount,0)<=0 then raise exception 'The referred account has no active paid subscription to calculate a percentage reward.'; end if;
   v_reward:=floor(v_subscription_amount*greatest(0,least(v_bps,10000))/10000.0);
 else
   select (value#>>'{}')::bigint into v_reward from public.platform_settings where key='affiliate_reward_kobo';
 end if;
 if coalesce(v_reward,0)<=0 then raise exception 'Affiliate reward is not configured.'; end if;
 v_ledger:=public.credit_wallet(v_referral.referrer_id,'affiliate',v_reward,'affiliate_referral','referral',v_referral.id,'affiliate-referral:'||v_referral.id::text,'Qualified referral reward',auth.uid());
 update public.referrals set status='rewarded',qualified_at=coalesce(qualified_at,now()),rewarded_at=now() where id=v_referral.id;
 insert into public.earnings(user_id,wallet_type,source_type,source_id,amount_kobo,status,approved_by,approved_at,ledger_id)
 values(v_referral.referrer_id,'affiliate','affiliate',v_referral.id,v_reward,'available',auth.uid(),now(),v_ledger)
 on conflict(source_type,source_id,user_id) do update set status='available',ledger_id=excluded.ledger_id;
 return v_ledger;
end; $$;

create or replace function public.get_my_daily_platform_tasks()
returns setof public.platform_tasks
language plpgsql security definer set search_path=public as $$
declare v_user uuid:=auth.uid(); v_today date:=(now() at time zone 'Africa/Lagos')::date; v_active boolean; v_premium boolean;
begin
  if v_user is null then raise exception 'Please sign in.'; end if;
  select exists(
    select 1 from public.user_subscriptions us
    join public.subscription_plans sp on sp.id=us.plan_id
    where us.user_id=v_user and us.status='active'
      and (us.ends_at is null or us.ends_at>now())
  ) into v_active;
  if not coalesce(v_active,false) then
    return;
  end if;
  select exists(
    select 1 from public.user_subscriptions us
    join public.subscription_plans sp on sp.id=us.plan_id
    where us.user_id=v_user and us.status='active'
      and (us.ends_at is null or us.ends_at>now())
      and lower(sp.name) like '%premium%'
  ) into v_premium;

  -- Once assigned, today's selection stays stable for that tasker.
  if not exists(select 1 from public.tasker_daily_task_feed f where f.tasker_id=v_user and f.feed_date=v_today) then
    insert into public.tasker_daily_task_feed(tasker_id,feed_date,task_id)
    select v_user,v_today,t.id
    from public.platform_tasks t
    where t.status='active'
      and (t.created_at at time zone 'Africa/Lagos')::date=v_today
      and t.expires_at>now()
      and (t.audience_tier='all' or v_premium)
    order by md5(t.id::text||v_user::text||v_today::text)
    limit 5
    on conflict do nothing;
  end if;

  return query
  select t.* from public.platform_tasks t
  join public.tasker_daily_task_feed f on f.task_id=t.id
  where f.tasker_id=v_user and f.feed_date=v_today
    and t.status='active' and t.expires_at>now()
  order by f.created_at,t.created_at;
end; $$;


commit;
