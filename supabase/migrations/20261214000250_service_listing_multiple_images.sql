begin;
alter table public.service_listings
  add column if not exists image_urls text[] not null default '{}';

update public.service_listings
set image_urls = '{}'::text[]
where image_urls is null;

comment on column public.service_listings.image_urls is
  'Public service listing gallery. Stores up to five approved image URLs.';
commit;
