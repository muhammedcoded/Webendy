-- Public guest homepage: expose only published marketplace records and safe task preview fields.
begin;

grant select on public.business_profiles, public.products to anon, authenticated;
grant select on public.service_listings, public.service_provider_profiles to anon, authenticated;

-- Explicit anonymous policies for the public catalogue. Private/draft records remain hidden.
drop policy if exists business_profiles_guest_read on public.business_profiles;
create policy business_profiles_guest_read on public.business_profiles
for select to anon using (status = 'published');

drop policy if exists products_public_or_owner on public.products;
drop policy if exists products_guest_read on public.products;
create policy products_guest_read on public.products
for select to anon, authenticated using (
  (status = 'published' and exists (
    select 1 from public.business_profiles b
    where b.id = business_id and b.status = 'published'
  ))
  or exists (select 1 from public.business_profiles b where b.id = business_id and b.owner_id = auth.uid())
  or public.is_staff()
);

-- Do not grant anonymous access to the platform_tasks table itself. Return only safe preview fields.
create or replace function public.get_public_homepage_tasks()
returns table (
  id uuid,
  title text,
  description text,
  category text,
  platform text,
  task_type text,
  reward_kobo bigint,
  quantity integer,
  completed_count integer,
  minimum_watch_seconds integer,
  audience_tier text,
  expires_at timestamptz
)
language sql
stable
security definer
set search_path = public
as $$
  select
    t.id,
    t.title,
    t.description,
    t.category,
    t.platform,
    t.task_type,
    t.reward_kobo,
    t.quantity,
    t.completed_count,
    t.minimum_watch_seconds,
    coalesce(t.audience_tier, 'all') as audience_tier,
    t.expires_at
  from public.platform_tasks t
  where t.status = 'active'
    and (t.expires_at is null or t.expires_at > now())
    and coalesce(t.completed_count, 0) < coalesce(t.quantity, 0)
  order by t.created_at desc
  limit 100;
$$;

revoke all on function public.get_public_homepage_tasks() from public;
grant execute on function public.get_public_homepage_tasks() to anon, authenticated;

commit;
