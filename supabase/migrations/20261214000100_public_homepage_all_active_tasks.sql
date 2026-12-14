begin;

-- Public visitors can preview every currently published, active task.
-- Participation remains protected by the authenticated task acceptance RPCs,
-- which enforce subscription eligibility and task limits server-side.
create or replace function public.get_public_homepage_tasks()
returns table (
  id uuid,
  title text,
  description text,
  category text,
  platform text,
  task_type text,
  reward_kobo bigint,
  quantity integer,
  completed_count integer,
  minimum_watch_seconds integer,
  audience_tier text,
  expires_at timestamptz
)
language sql
stable
security definer
set search_path = public
as $$
  select
    t.id,
    t.title,
    t.description,
    t.category,
    t.platform,
    t.task_type,
    t.reward_kobo,
    t.quantity,
    t.completed_count,
    t.minimum_watch_seconds,
    coalesce(t.audience_tier, 'all') as audience_tier,
    t.expires_at
  from public.platform_tasks t
  where t.status = 'active'
    and (t.expires_at is null or t.expires_at > now())
    and coalesce(t.completed_count, 0) < coalesce(t.quantity, 0)
  order by t.created_at desc;
$$;

revoke all on function public.get_public_homepage_tasks() from public;
grant execute on function public.get_public_homepage_tasks() to anon, authenticated;

commit;
