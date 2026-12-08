begin;
create table if not exists public.saved_items(
 id uuid primary key default gen_random_uuid(),
 user_id uuid not null references public.profiles(id) on delete cascade,
 item_type text not null check(item_type in ('news','product','business')),
 item_id uuid not null,
 title text not null,
 created_at timestamptz not null default now(),
 unique(user_id,item_type,item_id)
);
alter table public.saved_items enable row level security;
create policy saved_items_owner_all on public.saved_items for all using(user_id=auth.uid()) with check(user_id=auth.uid());
grant select,insert,delete on public.saved_items to authenticated;
commit;
