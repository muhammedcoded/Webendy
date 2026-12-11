begin;

-- Keep thread activity timestamps correct without requiring Taskers to update
-- the thread row directly after sending a message.
create or replace function public.touch_message_thread_on_message()
returns trigger
language plpgsql
security definer
set search_path = public
as $$
begin
  update public.message_threads
     set last_message_at = new.created_at,
         updated_at = now()
   where id = new.thread_id;
  return new;
end;
$$;

drop trigger if exists direct_messages_touch_thread on public.direct_messages;
create trigger direct_messages_touch_thread
after insert on public.direct_messages
for each row execute function public.touch_message_thread_on_message();

create index if not exists direct_messages_unread_idx
  on public.direct_messages(thread_id, read_at)
  where read_at is null;

-- Explicit admin inbox update policy for assignment/status management.
drop policy if exists message_threads_admin_update on public.message_threads;
create policy message_threads_admin_update on public.message_threads
for update to authenticated
using (public.has_role(array['super_admin','manager','support_admin']::public.app_role[]))
with check (public.has_role(array['super_admin','manager','support_admin']::public.app_role[]));

commit;
