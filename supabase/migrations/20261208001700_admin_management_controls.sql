begin;
create or replace function public.set_user_account_status(p_user_id uuid,p_status public.account_status)
returns void language plpgsql security definer set search_path = public as $$
declare v_target_role public.app_role;
begin
  if not public.has_role(array['super_admin','manager']::public.app_role[]) then raise exception 'Administrator permission required'; end if;
  if p_user_id=auth.uid() then raise exception 'You cannot change your own account status'; end if;
  select primary_role into v_target_role from public.profiles where id=p_user_id for update;
  if not found then raise exception 'User not found'; end if;
  if v_target_role='super_admin' and not public.has_role(array['super_admin']::public.app_role[]) then raise exception 'Only a Super Admin can manage another Super Admin'; end if;
  if p_status='closed' and v_target_role='super_admin' then raise exception 'Super Admin accounts cannot be closed through this action'; end if;
  update public.profiles set account_status=p_status,updated_at=now() where id=p_user_id;
  insert into public.audit_logs(actor_id,action,entity_type,entity_id,after_data) values(auth.uid(),'user_account_status_changed','profile',p_user_id::text,jsonb_build_object('status',p_status));
end; $$;

create or replace function public.set_business_profile_status(p_business_id uuid,p_status text)
returns void language plpgsql security definer set search_path = public as $$
begin
  if not public.has_role(array['super_admin','manager']::public.app_role[]) then raise exception 'Administrator permission required'; end if;
  if p_status not in ('draft','published','suspended') then raise exception 'Invalid business status'; end if;
  update public.business_profiles set status=p_status,updated_at=now() where id=p_business_id;
  if not found then raise exception 'Business profile not found'; end if;
  insert into public.audit_logs(actor_id,action,entity_type,entity_id,after_data) values(auth.uid(),'business_status_changed','business_profile',p_business_id::text,jsonb_build_object('status',p_status));
end; $$;

create or replace function public.set_product_status(p_product_id uuid,p_status text)
returns void language plpgsql security definer set search_path = public as $$
begin
  if not public.has_role(array['super_admin','manager']::public.app_role[]) then raise exception 'Administrator permission required'; end if;
  if p_status not in ('draft','published','archived') then raise exception 'Invalid product status'; end if;
  update public.products set status=p_status,updated_at=now() where id=p_product_id;
  if not found then raise exception 'Product not found'; end if;
  insert into public.audit_logs(actor_id,action,entity_type,entity_id,after_data) values(auth.uid(),'product_status_changed','product',p_product_id::text,jsonb_build_object('status',p_status));
end; $$;


create or replace function public.set_advertiser_asset_status(p_asset_id uuid,p_status text)
returns void language plpgsql security definer set search_path = public as $$
begin
  if not public.has_role(array['super_admin','manager']::public.app_role[]) then raise exception 'Administrator permission required'; end if;
  if p_status not in ('active','archived') then raise exception 'Invalid advertiser asset status'; end if;
  update public.advertiser_assets set status=p_status,updated_at=now() where id=p_asset_id;
  if not found then raise exception 'Advertiser asset not found'; end if;
  insert into public.audit_logs(actor_id,action,entity_type,entity_id,after_data) values(auth.uid(),'advertiser_asset_status_changed','advertiser_asset',p_asset_id::text,jsonb_build_object('status',p_status));
end; $$;

create or replace function public.set_platform_setting(p_key text,p_value jsonb,p_description text default null)
returns void language plpgsql security definer set search_path = public as $$
begin
  if not public.has_role(array['super_admin']::public.app_role[]) then raise exception 'Super Admin permission required'; end if;
  update public.platform_settings set value=p_value,description=coalesce(p_description,description),updated_at=now() where key=p_key;
  if not found then raise exception 'Platform setting not found'; end if;
  insert into public.audit_logs(actor_id,action,entity_type,entity_id,after_data) values(auth.uid(),'platform_setting_updated','platform_setting',p_key,jsonb_build_object('value',p_value));
end; $$;

create or replace function public.mark_notification_read(p_notification_id uuid)
returns void language plpgsql security definer set search_path = public as $$
begin
  update public.notifications set read_at=coalesce(read_at,now()) where id=p_notification_id and user_id=auth.uid();
  if not found then raise exception 'Notification not found'; end if;
end; $$;

grant execute on function public.set_user_account_status(uuid,public.account_status) to authenticated;
grant execute on function public.set_business_profile_status(uuid,text) to authenticated;
grant execute on function public.set_product_status(uuid,text) to authenticated;
grant execute on function public.set_advertiser_asset_status(uuid,text) to authenticated;
grant execute on function public.set_platform_setting(text,jsonb,text) to authenticated;
grant execute on function public.mark_notification_read(uuid) to authenticated;
commit;
