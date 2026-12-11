begin;
alter table public.platform_tasks
  add column if not exists android_url text,
  add column if not exists ios_url text;
commit;
