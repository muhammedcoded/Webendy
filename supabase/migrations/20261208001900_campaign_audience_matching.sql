begin;
alter table public.profiles add column if not exists date_of_birth date;
alter table public.profiles add column if not exists gender text;
alter table public.profiles add column if not exists country text default 'Nigeria';
alter table public.profiles add column if not exists state text;
alter table public.profiles add column if not exists city text;
alter table public.profiles add column if not exists interests text[] not null default '{}';
alter table public.profiles add column if not exists preferred_language text default 'English';
alter table public.profiles add column if not exists preferred_devices text[] not null default '{Mobile Phones}';
grant update(date_of_birth,gender,country,state,city,interests,preferred_language,preferred_devices) on public.profiles to authenticated;

create or replace function public.is_campaign_target_match(p_campaign_id uuid,p_user_id uuid)
returns boolean language plpgsql stable security definer set search_path = public as $$
declare v_target jsonb; v_profile public.profiles; v_age integer; v_location text; v_gender text; v_language text; v_device text;
begin
  select targeting into v_target from public.campaigns where id=p_campaign_id;
  select * into v_profile from public.profiles where id=p_user_id;
  if not found then return false; end if;
  v_location:=coalesce(v_target->>'location','Worldwide');
  if v_location not in ('Worldwide','All','') then
    if v_location='Nigeria' then if lower(coalesce(v_profile.country,'Nigeria'))<>'nigeria' then return false; end if;
    elsif lower(coalesce(v_profile.country,''))<>lower(v_location) and lower(coalesce(v_profile.state,''))<>lower(v_location) and lower(coalesce(v_profile.city,''))<>lower(v_location) then return false; end if;
  end if;
  if v_profile.date_of_birth is not null then v_age:=date_part('year',age(current_date,v_profile.date_of_birth))::integer;else v_age:=null;end if;
  if (v_target ? 'age_min' or v_target ? 'age_max') and v_age is null then return false;end if;
  if v_target ? 'age_min' and v_age<(v_target->>'age_min')::integer then return false;end if;
  if v_target ? 'age_max' and v_age>(v_target->>'age_max')::integer then return false;end if;
  v_gender:=coalesce(v_target->>'gender','All');if v_gender<>'All' and (v_profile.gender is null or lower(v_profile.gender)<>lower(v_gender)) then return false;end if;
  v_language:=coalesce(v_target->>'language','All Languages');if v_language not in ('All Languages','All','') and (v_profile.preferred_language is null or lower(v_profile.preferred_language)<>lower(v_language)) then return false;end if;
  if jsonb_typeof(v_target->'interests')='array' and jsonb_array_length(v_target->'interests')>0 then
    if not exists(select 1 from jsonb_array_elements_text(v_target->'interests') i(value) where i.value=any(v_profile.interests)) then return false;end if;
  end if;
  v_device:=coalesce(v_target->>'devices','All Devices');if v_device not in ('All Devices','All','') and not(v_device=any(v_profile.preferred_devices)) then return false;end if;
  return true;
end; $$;

create or replace function public.get_available_campaign_tasks()
returns table(id uuid,campaign_id uuid,title text,task_instructions text,destination_url text,required_quantity integer,approved_quantity integer,tasker_reward_kobo bigint,category text,platform text,campaign_name text)
language sql stable security definer set search_path = public as $$
  select ct.id,ct.campaign_id,ct.title,ct.task_instructions,ct.destination_url,ct.required_quantity,ct.approved_quantity,ct.tasker_reward_kobo,tc.category,tc.platform,c.campaign_name
  from public.campaign_tasks ct join public.campaigns c on c.id=ct.campaign_id join public.task_catalog tc on tc.id=ct.catalog_task_id
  where auth.uid() is not null and public.has_role(array['tasker','customer']::public.app_role[]) and c.status='running' and ct.status='published' and ct.approved_quantity<ct.required_quantity and ct.tasker_reward_kobo>0
    and public.is_campaign_target_match(c.id,auth.uid())
    and (jsonb_typeof(c.targeting->'platforms') is distinct from 'array' or jsonb_array_length(c.targeting->'platforms')=0 or exists(select 1 from jsonb_array_elements_text(c.targeting->'platforms') x(value) where x.value='All Platforms' or tc.platform ilike split_part(x.value,' (',1)||'%'))
    and not exists(select 1 from public.task_assignments a where a.campaign_task_id=ct.id and a.tasker_id=auth.uid() and a.status not in ('rejected','cancelled'))
  order by ct.created_at desc;
$$;

-- Enforce audience matching at acceptance as well as in the visible task list.
create or replace function public.accept_campaign_task(p_campaign_task_id uuid)
returns uuid language plpgsql security definer set search_path = public as $$
declare v_user uuid:=auth.uid(); v_task public.campaign_tasks; v_campaign public.campaigns; v_id uuid; v_taken integer; v_existing public.task_assignments;
begin
  if v_user is null or not public.has_role(array['tasker','customer']::public.app_role[]) then raise exception 'Tasker account required'; end if;
  select * into v_task from public.campaign_tasks where id=p_campaign_task_id for update;
  if not found or v_task.status<>'published' then raise exception 'Task is not available'; end if;
  select * into v_campaign from public.campaigns where id=v_task.campaign_id;
  if v_campaign.status<>'running' or (v_campaign.ends_at is not null and v_campaign.ends_at<now()) then raise exception 'Campaign is not active'; end if;
  if not exists(select 1 from public.user_subscriptions us where us.user_id=v_user and us.status='active' and us.ends_at>now()) then raise exception 'An active Webendy Tasker subscription is required before accepting tasks'; end if;
  if not public.is_campaign_target_match(v_campaign.id,v_user) then raise exception 'Your account does not match this campaign audience'; end if;
  if not exists(select 1 from public.task_catalog tc where tc.id=v_task.catalog_task_id and (jsonb_typeof(v_campaign.targeting->'platforms') is distinct from 'array' or jsonb_array_length(v_campaign.targeting->'platforms')=0 or exists(select 1 from jsonb_array_elements_text(v_campaign.targeting->'platforms') x(value) where x.value='All Platforms' or tc.platform ilike split_part(x.value,' (',1)||'%'))) then raise exception 'This task is not available for your selected platform audience'; end if;
  if v_task.tasker_reward_kobo<=0 then raise exception 'Task reward has not been configured by Webendy'; end if;
  select * into v_existing from public.task_assignments where campaign_task_id=p_campaign_task_id and tasker_id=v_user for update;
  if found then if v_existing.status='rejected' then update public.task_assignments set status='in_progress',reward_kobo=v_task.tasker_reward_kobo,proof_text=null,proof_url=null,submitted_at=null,reviewed_at=null,reviewed_by=null,reviewer_note=null,updated_at=now() where id=v_existing.id;return v_existing.id;end if;raise exception 'You have already accepted this task';end if;
  select count(*) into v_taken from public.task_assignments where campaign_task_id=p_campaign_task_id and status not in ('rejected','cancelled');if v_taken>=v_task.required_quantity then raise exception 'Task quantity has been filled';end if;
  insert into public.task_assignments(campaign_task_id,tasker_id,reward_kobo,status) values(p_campaign_task_id,v_user,v_task.tasker_reward_kobo,'in_progress') returning id into v_id;return v_id;
end; $$;

revoke all on function public.is_campaign_target_match(uuid,uuid) from public,anon,authenticated;
grant execute on function public.get_available_campaign_tasks() to authenticated;
grant execute on function public.accept_campaign_task(uuid) to authenticated;
commit;
