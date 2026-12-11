begin;
alter table public.products add column if not exists category text not null default 'General';
alter table public.business_profiles add column if not exists category text not null default 'General';
create index if not exists products_published_category_created_idx on public.products(category,created_at desc) where status='published';
create index if not exists businesses_published_category_created_idx on public.business_profiles(category,created_at desc) where status='published';
commit;
