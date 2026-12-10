-- Include the original publication timestamp in the Tasker available-task feed.
-- This allows the dashboard to show today's newly published tasks and a date on every task.
begin;

drop function if exists public.get_available_campaign_tasks();

create function public.get_available_campaign_tasks()
returns table(
  id uuid,
  campaign_id uuid,
  title text,
  task_instructions text,
  destination_url text,
  required_quantity integer,
  approved_quantity integer,
  tasker_reward_kobo bigint,
  category text,
  platform text,
  campaign_name text,
  created_at timestamptz
)
language sql stable security definer set search_path = public as $$
  select
    ct.id,
    ct.campaign_id,
    ct.title,
    ct.task_instructions,
    ct.destination_url,
    ct.required_quantity,
    ct.approved_quantity,
    ct.tasker_reward_kobo,
    tc.category,
    tc.platform,
    c.campaign_name,
    ct.created_at
  from public.campaign_tasks ct
  join public.campaigns c on c.id=ct.campaign_id
  join public.task_catalog tc on tc.id=ct.catalog_task_id
  where auth.uid() is not null
    and public.has_role(array['tasker','customer']::public.app_role[])
    and c.status='running'
    and ct.status='published'
    and ct.approved_quantity<ct.required_quantity
    and ct.tasker_reward_kobo>0
    and public.is_campaign_target_match(c.id,auth.uid())
    and (
      jsonb_typeof(c.targeting->'platforms') is distinct from 'array'
      or jsonb_array_length(c.targeting->'platforms')=0
      or exists(
        select 1 from jsonb_array_elements_text(c.targeting->'platforms') x(value)
        where x.value='All Platforms' or tc.platform ilike split_part(x.value,' (',1)||'%'
      )
    )
    and not exists(
      select 1 from public.task_assignments a
      where a.campaign_task_id=ct.id
        and a.tasker_id=auth.uid()
        and a.status not in ('rejected','cancelled')
    )
  order by ct.created_at desc;
$$;

revoke all on function public.get_available_campaign_tasks() from public, anon;
grant execute on function public.get_available_campaign_tasks() to authenticated;
commit;
