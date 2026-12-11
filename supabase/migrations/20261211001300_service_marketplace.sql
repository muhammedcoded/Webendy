begin;
create table if not exists public.service_listings (
 id uuid primary key default gen_random_uuid(),
 owner_id uuid not null references public.profiles(id) on delete cascade,
 business_id uuid references public.business_profiles(id) on delete set null,
 title text not null check(length(trim(title)) between 3 and 100),
 category text not null,
 description text not null check(length(trim(description)) between 20 and 3000),
 price_kobo bigint not null default 0 check(price_kobo>=0),
 pricing_type text not null default 'fixed' check(pricing_type in ('fixed','starting_at','quote')),
 whatsapp text,
 status text not null default 'draft' check(status in ('draft','published','archived')),
 created_at timestamptz not null default now(),updated_at timestamptz not null default now()
);
create index if not exists service_listings_public_idx on public.service_listings(status,category,created_at desc);
create index if not exists service_listings_owner_idx on public.service_listings(owner_id,created_at desc);
alter table public.service_listings enable row level security;
drop policy if exists service_listings_public_read on public.service_listings;
create policy service_listings_public_read on public.service_listings for select to authenticated using(status='published' or owner_id=auth.uid() or public.has_role(array['super_admin','manager']::public.app_role[]));
drop policy if exists service_listings_owner_insert on public.service_listings;
create policy service_listings_owner_insert on public.service_listings for insert to authenticated with check(owner_id=auth.uid() and public.has_role(array['tasker']::public.app_role[]));
drop policy if exists service_listings_owner_update on public.service_listings;
create policy service_listings_owner_update on public.service_listings for update to authenticated using(owner_id=auth.uid() or public.has_role(array['super_admin','manager']::public.app_role[])) with check(owner_id=auth.uid() or public.has_role(array['super_admin','manager']::public.app_role[]));
drop policy if exists service_listings_owner_delete on public.service_listings;
create policy service_listings_owner_delete on public.service_listings for delete to authenticated using(owner_id=auth.uid() or public.has_role(array['super_admin']::public.app_role[]));
create or replace function public.set_service_listing_status(p_service_id uuid,p_status text)
returns void language plpgsql security definer set search_path=public as $$
declare v_before text;
begin
 if not public.has_role(array['super_admin','manager']::public.app_role[]) then raise exception 'Administrator permission required'; end if;
 if p_status not in ('draft','published','archived') then raise exception 'Invalid service listing status'; end if;
 select status into v_before from public.service_listings where id=p_service_id for update;
 if not found then raise exception 'Service listing not found'; end if;
 update public.service_listings set status=p_status,updated_at=now() where id=p_service_id;
 insert into public.audit_logs(actor_id,action,entity_type,entity_id,before_data,after_data)
 values(auth.uid(),'service_listing_status_changed','service_listing',p_service_id::text,jsonb_build_object('status',v_before),jsonb_build_object('status',p_status));
end; $$;
grant execute on function public.set_service_listing_status(uuid,text) to authenticated;
commit;
