begin;

-- Direct Admin <-> Tasker conversations, separate from formal support tickets.
create table if not exists public.message_threads (
  id uuid primary key default gen_random_uuid(),
  tasker_id uuid not null references public.profiles(id) on delete cascade,
  admin_id uuid references public.profiles(id) on delete set null,
  subject text not null check (length(trim(subject)) between 3 and 160),
  status text not null default 'open' check (status in ('open','pending','resolved','closed')),
  last_message_at timestamptz not null default now(),
  created_at timestamptz not null default now(),
  updated_at timestamptz not null default now()
);
create index if not exists message_threads_tasker_idx on public.message_threads(tasker_id,last_message_at desc);
create index if not exists message_threads_admin_idx on public.message_threads(admin_id,last_message_at desc);
create index if not exists message_threads_status_idx on public.message_threads(status,last_message_at desc);

create table if not exists public.direct_messages (
  id uuid primary key default gen_random_uuid(),
  thread_id uuid not null references public.message_threads(id) on delete cascade,
  sender_id uuid not null references public.profiles(id) on delete cascade,
  body text not null check (length(trim(body)) between 1 and 10000),
  read_at timestamptz,
  created_at timestamptz not null default now()
);
create index if not exists direct_messages_thread_idx on public.direct_messages(thread_id,created_at);

alter table public.message_threads enable row level security;
alter table public.direct_messages enable row level security;

drop policy if exists message_threads_participant_read on public.message_threads;
create policy message_threads_participant_read on public.message_threads
for select to authenticated using (
  tasker_id = auth.uid() or admin_id = auth.uid()
  or public.has_role(array['super_admin','manager','support_admin']::public.app_role[])
);
drop policy if exists message_threads_tasker_create on public.message_threads;
create policy message_threads_tasker_create on public.message_threads
for insert to authenticated with check (
  tasker_id = auth.uid() and admin_id is null
  and public.has_role(array['tasker']::public.app_role[])
);
drop policy if exists message_threads_admin_update on public.message_threads;
create policy message_threads_admin_update on public.message_threads
for update to authenticated using (
  public.has_role(array['super_admin','manager','support_admin']::public.app_role[])
) with check (
  public.has_role(array['super_admin','manager','support_admin']::public.app_role[])
);

drop policy if exists direct_messages_participant_read on public.direct_messages;
create policy direct_messages_participant_read on public.direct_messages
for select to authenticated using (
  exists (
    select 1 from public.message_threads t
    where t.id = thread_id and (
      t.tasker_id = auth.uid() or t.admin_id = auth.uid()
      or public.has_role(array['super_admin','manager','support_admin']::public.app_role[])
    )
  )
);
drop policy if exists direct_messages_participant_insert on public.direct_messages;
create policy direct_messages_participant_insert on public.direct_messages
for insert to authenticated with check (
  sender_id = auth.uid() and exists (
    select 1 from public.message_threads t
    where t.id = thread_id and (
      t.tasker_id = auth.uid() or t.admin_id = auth.uid()
      or public.has_role(array['super_admin','manager','support_admin']::public.app_role[])
    ) and t.status <> 'closed'
  )
);
drop policy if exists direct_messages_read_update on public.direct_messages;
create policy direct_messages_read_update on public.direct_messages
for update to authenticated using (
  exists (
    select 1 from public.message_threads t
    where t.id = thread_id and (
      t.tasker_id = auth.uid() or t.admin_id = auth.uid()
      or public.has_role(array['super_admin','manager','support_admin']::public.app_role[])
    )
  )
) with check (
  exists (
    select 1 from public.message_threads t
    where t.id = thread_id and (
      t.tasker_id = auth.uid() or t.admin_id = auth.uid()
      or public.has_role(array['super_admin','manager','support_admin']::public.app_role[])
    )
  )
);

-- Provider workspace metadata and moderation state for service sellers.
create table if not exists public.service_provider_profiles (
  id uuid primary key default gen_random_uuid(),
  owner_id uuid not null unique references public.profiles(id) on delete cascade,
  display_name text not null check (length(trim(display_name)) between 2 and 100),
  headline text,
  bio text not null default '' check (length(bio) <= 4000),
  categories text[] not null default '{}',
  location text,
  portfolio_url text,
  contact_whatsapp text,
  verification_status text not null default 'unverified' check (verification_status in ('unverified','pending','verified','rejected')),
  status text not null default 'active' check (status in ('active','suspended')),
  created_at timestamptz not null default now(),
  updated_at timestamptz not null default now()
);
create index if not exists service_provider_profiles_public_idx on public.service_provider_profiles(status,verification_status,created_at desc);

alter table public.service_provider_profiles enable row level security;
drop policy if exists service_provider_profiles_public_read on public.service_provider_profiles;
create policy service_provider_profiles_public_read on public.service_provider_profiles
for select to authenticated using (
  (status = 'active' and verification_status = 'verified')
  or owner_id = auth.uid()
  or public.has_role(array['super_admin','manager','support_admin']::public.app_role[])
);
drop policy if exists service_provider_profiles_owner_insert on public.service_provider_profiles;
create policy service_provider_profiles_owner_insert on public.service_provider_profiles
for insert to authenticated with check (owner_id = auth.uid());
drop policy if exists service_provider_profiles_owner_update on public.service_provider_profiles;
create policy service_provider_profiles_owner_update on public.service_provider_profiles
for update to authenticated using (
  owner_id = auth.uid() or public.has_role(array['super_admin','manager']::public.app_role[])
) with check (
  owner_id = auth.uid() or public.has_role(array['super_admin','manager']::public.app_role[])
);

commit;
