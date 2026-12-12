begin;

grant select on public.service_listings, public.service_provider_profiles to anon, authenticated;
grant insert, update, delete on public.service_listings to authenticated;
grant insert, update on public.service_provider_profiles to authenticated;

-- New listings wait for administrator approval. Rejected listings remain visible to their owner/admin only.
alter table public.service_listings drop constraint if exists service_listings_status_check;
alter table public.service_listings add constraint service_listings_status_check check(status in ('draft','pending','published','archived','rejected'));

-- Existing published services remain published; newly submitted listings are moderated.
drop policy if exists service_listings_public_read on public.service_listings;
create policy service_listings_public_read on public.service_listings
for select to anon,authenticated using (
  status='published' or owner_id=auth.uid() or public.has_role(array['super_admin','manager']::public.app_role[])
);

drop policy if exists service_provider_profiles_public_read on public.service_provider_profiles;
create policy service_provider_profiles_public_read on public.service_provider_profiles
for select to anon,authenticated using (
  (status='active' and verification_status='verified')
  or owner_id=auth.uid()
  or public.has_role(array['super_admin','manager','support_admin']::public.app_role[])
);

-- Service providers must be Taskers; administrators can still moderate provider profiles.
drop policy if exists service_provider_profiles_owner_insert on public.service_provider_profiles;
create policy service_provider_profiles_owner_insert on public.service_provider_profiles
for insert to authenticated with check (owner_id=auth.uid() and public.has_role(array['tasker']::public.app_role[]));

commit;
