begin;
create unique index if not exists campaign_tasks_campaign_catalog_uidx on public.campaign_tasks(campaign_id,catalog_task_id);

create or replace function public.update_campaign_draft(p_campaign_id uuid,p_campaign_name text,p_budget_kobo bigint,p_starts_at timestamptz,p_ends_at timestamptz,p_targeting jsonb,p_requirements text)
returns void language plpgsql security definer set search_path = public as $$
begin
  if auth.uid() is null or not public.has_role(array['advertiser']::public.app_role[]) then raise exception 'Advertiser account required'; end if;
  if p_budget_kobo<100000 then raise exception 'Campaign budget must be at least ₦1,000'; end if;
  if p_ends_at<=p_starts_at or p_ends_at-p_starts_at>interval '90 days' then raise exception 'Campaign duration must be between 1 and 90 days'; end if;
  update public.campaigns set campaign_name=trim(p_campaign_name),budget_kobo=p_budget_kobo,starts_at=p_starts_at,ends_at=p_ends_at,targeting=coalesce(p_targeting,'{}'::jsonb),additional_requirements=p_requirements,updated_at=now()
  where id=p_campaign_id and advertiser_id=auth.uid() and status='draft';
  if not found then raise exception 'Editable campaign draft not found'; end if;
end; $$;

create or replace function public.sync_campaign_tasks(p_campaign_id uuid,p_task_ids uuid[],p_required_quantity integer,p_destination_url text,p_task_instructions text)
returns void language plpgsql security definer set search_path = public as $$
declare v_task_id uuid; v_catalog public.task_catalog; v_campaign_id uuid;
begin
  if auth.uid() is null or not public.has_role(array['advertiser']::public.app_role[]) then raise exception 'Advertiser account required'; end if;
  if p_required_quantity<1 or p_required_quantity>1000000 then raise exception 'Required quantity is outside the permitted range'; end if;
  if coalesce(array_length(p_task_ids,1),0)>0 and coalesce(trim(p_destination_url),'')<>'' and p_destination_url !~* '^https?://' then raise exception 'Enter a valid destination URL'; end if;
  select id into v_campaign_id from public.campaigns where id=p_campaign_id and advertiser_id=auth.uid() and status='draft' for update;
  if not found then raise exception 'Editable campaign draft not found'; end if;
  if coalesce(array_length(p_task_ids,1),0)>30 then raise exception 'Select no more than 30 task types per campaign'; end if;
  delete from public.campaign_tasks where campaign_id=p_campaign_id and (coalesce(array_length(p_task_ids,1),0)=0 or catalog_task_id<>all(p_task_ids));
  foreach v_task_id in array coalesce(p_task_ids,'{}'::uuid[]) loop
    select * into v_catalog from public.task_catalog where id=v_task_id and active=true;
    if not found then raise exception 'One of the selected task types is unavailable'; end if;
    if v_catalog.tasker_reward_kobo<=0 then raise exception 'Tasker reward is not configured for %',v_catalog.title; end if;
    insert into public.campaign_tasks(campaign_id,catalog_task_id,title,task_instructions,destination_url,required_quantity,advertiser_unit_price_kobo,tasker_reward_kobo,status)
    values(p_campaign_id,v_catalog.id,v_catalog.title,p_task_instructions,p_destination_url,p_required_quantity,v_catalog.advertiser_price_kobo,v_catalog.tasker_reward_kobo,'draft')
    on conflict(campaign_id,catalog_task_id) do update set title=excluded.title,task_instructions=excluded.task_instructions,destination_url=excluded.destination_url,required_quantity=excluded.required_quantity,advertiser_unit_price_kobo=excluded.advertiser_unit_price_kobo,tasker_reward_kobo=excluded.tasker_reward_kobo,updated_at=now();
  end loop;
end; $$;

grant execute on function public.update_campaign_draft(uuid,text,bigint,timestamptz,timestamptz,jsonb,text) to authenticated;
grant execute on function public.sync_campaign_tasks(uuid,uuid[],integer,text,text) to authenticated;
commit;
