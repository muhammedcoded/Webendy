begin;
alter table public.products add column if not exists category text not null default 'General';
create index if not exists products_published_category_created_idx on public.products(category,created_at desc) where status='published';
commit;
