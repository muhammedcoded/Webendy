begin;

create or replace function public.accept_campaign_task(p_campaign_task_id uuid)
returns uuid language plpgsql security definer set search_path = public as $$
declare v_user uuid:=auth.uid(); v_task public.campaign_tasks; v_campaign public.campaigns; v_id uuid; v_taken integer;
begin
  if v_user is null or not public.has_role(array['tasker','customer']::public.app_role[]) then raise exception 'Tasker account required'; end if;
  select * into v_task from public.campaign_tasks where id=p_campaign_task_id for update;
  if not found or v_task.status<>'published' then raise exception 'Task is not available'; end if;
  select * into v_campaign from public.campaigns where id=v_task.campaign_id;
  if v_campaign.status<>'running' or (v_campaign.ends_at is not null and v_campaign.ends_at<now()) then raise exception 'Campaign is not active'; end if;
  if v_task.tasker_reward_kobo<=0 then raise exception 'Task reward has not been configured by Webendy'; end if;
  select count(*) into v_taken from public.task_assignments where campaign_task_id=p_campaign_task_id and status not in ('rejected','cancelled');
  if v_taken>=v_task.required_quantity then raise exception 'Task quantity has been filled'; end if;
  insert into public.task_assignments(campaign_task_id,tasker_id,reward_kobo,status)
  values(p_campaign_task_id,v_user,v_task.tasker_reward_kobo,'in_progress') returning id into v_id;
  return v_id;
exception when unique_violation then raise exception 'You have already accepted this task';
end; $$;

create or replace function public.submit_task_proof(p_assignment_id uuid,p_proof_text text,p_proof_url text default null)
returns void language plpgsql security definer set search_path = public as $$
begin
  if length(trim(coalesce(p_proof_text,'')))=0 and length(trim(coalesce(p_proof_url,'')))=0 then raise exception 'Provide a completion note or proof attachment'; end if;
  update public.task_assignments set proof_text=nullif(trim(p_proof_text),''),proof_url=nullif(trim(p_proof_url),''),status='submitted',submitted_at=now(),updated_at=now()
  where id=p_assignment_id and tasker_id=auth.uid() and status='in_progress';
  if not found then raise exception 'Task assignment not found or cannot be submitted'; end if;
end; $$;

create or replace function public.set_tasker_reward(p_catalog_task_id uuid,p_reward_kobo bigint)
returns void language plpgsql security definer set search_path = public as $$
begin
  if not public.has_role(array['super_admin','manager']::public.app_role[]) then raise exception 'Administrator permission required'; end if;
  if p_reward_kobo<1 then raise exception 'Tasker reward must be greater than zero'; end if;
  update public.task_catalog set tasker_reward_kobo=p_reward_kobo,updated_at=now() where id=p_catalog_task_id;
  if not found then raise exception 'Task catalogue item not found'; end if;
end; $$;

create or replace function public.approve_campaign(p_campaign_id uuid)
returns void language plpgsql security definer set search_path = public as $$
declare v_campaign public.campaigns; v_task_count integer; v_unpriced integer;
begin
  if not public.has_role(array['super_admin','manager']::public.app_role[]) then raise exception 'Administrator permission required'; end if;
  select * into v_campaign from public.campaigns where id=p_campaign_id for update;
  if not found or v_campaign.status<>'pending_review' then raise exception 'Campaign is not awaiting approval'; end if;
  if not exists(select 1 from public.payment_transactions where related_id=p_campaign_id and purpose='campaign' and status='success') then raise exception 'Campaign payment has not been confirmed'; end if;
  select count(*) into v_task_count from public.campaign_tasks where campaign_id=p_campaign_id;
  select count(*) into v_unpriced from public.campaign_tasks where campaign_id=p_campaign_id and tasker_reward_kobo<=0;
  if v_task_count=0 or v_unpriced>0 then raise exception 'Campaign tasks are missing or have unconfigured tasker rewards'; end if;
  update public.campaigns set status=case when starts_at is not null and starts_at>now() then 'scheduled'::public.campaign_status else 'running'::public.campaign_status end,updated_at=now() where id=p_campaign_id;
  update public.campaign_tasks set status='published',updated_at=now() where campaign_id=p_campaign_id;
end; $$;

create or replace function public.reject_campaign(p_campaign_id uuid,p_reason text)
returns void language plpgsql security definer set search_path = public as $$
begin
  if not public.has_role(array['super_admin','manager']::public.app_role[]) then raise exception 'Administrator permission required'; end if;
  update public.campaigns set status='rejected',additional_requirements=concat_ws(E'\n',additional_requirements,'Review decision: '||coalesce(nullif(trim(p_reason),''),'Rejected by Webendy')),updated_at=now()
  where id=p_campaign_id and status='pending_review';
  if not found then raise exception 'Campaign is not awaiting review'; end if;
  update public.campaign_tasks set status='cancelled',updated_at=now() where campaign_id=p_campaign_id;
end; $$;

-- Validate campaign task spend before Paystack initialization.
create or replace function public.get_campaign_payable_kobo(p_campaign_id uuid)
returns bigint language plpgsql security definer set search_path = public as $$
declare v_campaign public.campaigns; v_task_cost bigint; v_fee_bps bigint; v_vat_bps bigint; v_fee bigint; v_vat bigint;
begin
  select * into v_campaign from public.campaigns where id=p_campaign_id and advertiser_id=auth.uid();
  if not found or v_campaign.status<>'draft' then raise exception 'Your campaign draft was not found'; end if;
  select coalesce(sum(required_quantity::bigint*advertiser_unit_price_kobo),0) into v_task_cost from public.campaign_tasks where campaign_id=p_campaign_id;
  if v_task_cost=0 then raise exception 'Add at least one campaign task'; end if;
  if v_task_cost>v_campaign.budget_kobo then raise exception 'Selected task quantities exceed your campaign budget'; end if;
  select (value#>>'{}')::bigint into v_fee_bps from public.platform_settings where key='advertiser_platform_fee_bps';
  select (value#>>'{}')::bigint into v_vat_bps from public.platform_settings where key='vat_bps';
  v_fee:=round(v_campaign.budget_kobo*coalesce(v_fee_bps,500)/10000.0);
  v_vat:=round((v_campaign.budget_kobo+v_fee)*coalesce(v_vat_bps,750)/10000.0);
  update public.campaigns set platform_fee_kobo=v_fee,vat_kobo=v_vat,total_due_kobo=budget_kobo+v_fee+v_vat where id=p_campaign_id;
  return v_campaign.budget_kobo+v_fee+v_vat;
end; $$;

grant execute on function public.set_tasker_reward(uuid,bigint) to authenticated;
grant execute on function public.approve_campaign(uuid) to authenticated;
grant execute on function public.reject_campaign(uuid,text) to authenticated;
grant execute on function public.get_campaign_payable_kobo(uuid) to authenticated;
commit;
