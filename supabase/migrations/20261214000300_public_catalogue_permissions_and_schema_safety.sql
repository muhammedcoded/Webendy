begin;

-- Keep public catalogue columns present even when an earlier optional migration was skipped.
alter table public.business_profiles add column if not exists category text not null default 'General';
alter table public.business_profiles add column if not exists cover_url text;
alter table public.products add column if not exists category text not null default 'General';
alter table public.service_listings add column if not exists image_urls text[] not null default '{}';

-- Public read access is restricted to approved/published catalogue content.
grant select on public.business_profiles, public.products, public.service_listings,
  public.service_provider_profiles, public.news_posts to anon, authenticated;

drop policy if exists business_profiles_guest_read on public.business_profiles;
create policy business_profiles_guest_read on public.business_profiles
  for select to anon, authenticated using (status = 'published' or owner_id = auth.uid() or public.is_staff());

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

drop policy if exists service_listings_public_read on public.service_listings;
create policy service_listings_public_read on public.service_listings
  for select to anon, authenticated using (
    status = 'published' or owner_id = auth.uid() or public.has_role(array['super_admin','manager']::public.app_role[])
  );

drop policy if exists service_provider_profiles_public_read on public.service_provider_profiles;
create policy service_provider_profiles_public_read on public.service_provider_profiles
  for select to anon, authenticated using (
    (status = 'active' and verification_status = 'verified')
    or owner_id = auth.uid()
    or public.has_role(array['super_admin','manager','support_admin']::public.app_role[])
  );

drop policy if exists news_posts_public_read on public.news_posts;
create policy news_posts_public_read on public.news_posts
  for select to anon, authenticated using (status = 'published' or author_id = auth.uid() or public.is_staff());

commit;
