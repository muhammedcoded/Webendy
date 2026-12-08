begin;
alter table public.profiles add column if not exists company_name text;
revoke update on public.profiles from authenticated;
grant update(full_name,phone,avatar_url,company_name) on public.profiles to authenticated;

create or replace function public.set_campaign_paused(p_campaign_id uuid,p_paused boolean)
returns void language plpgsql security definer set search_path = public as $$
declare v_campaign public.campaigns;
begin
  select * into v_campaign from public.campaigns where id=p_campaign_id and advertiser_id=auth.uid() for update;
  if not found then raise exception 'Campaign not found'; end if;
  if p_paused and v_campaign.status<>'running' then raise exception 'Only running campaigns can be paused'; end if;
  if not p_paused and v_campaign.status<>'paused' then raise exception 'Only paused campaigns can be resumed'; end if;
  update public.campaigns set status=case when p_paused then 'paused'::public.campaign_status else 'running'::public.campaign_status end,updated_at=now() where id=p_campaign_id;
  update public.campaign_tasks set status=case when p_paused then 'paused'::public.task_status else 'published'::public.task_status end,updated_at=now() where campaign_id=p_campaign_id;
end; $$;

create or replace function public.delete_campaign_draft(p_campaign_id uuid)
returns void language plpgsql security definer set search_path = public as $$
begin
  delete from public.campaigns where id=p_campaign_id and advertiser_id=auth.uid() and status='draft';
  if not found then raise exception 'Only your unpaid draft campaigns can be deleted'; end if;
end; $$;

create or replace function public.create_support_ticket(p_subject text,p_category text,p_message text)
returns uuid language plpgsql security definer set search_path = public as $$
declare v_ticket uuid; v_number text;
begin
  if auth.uid() is null then raise exception 'Authentication required'; end if;
  if length(trim(coalesce(p_subject,'')))<4 or length(trim(coalesce(p_message,'')))<10 then raise exception 'Enter a subject and a message with at least 10 characters'; end if;
  v_number:='WB-'||to_char(now(),'YYMMDD')||'-'||upper(substr(replace(gen_random_uuid()::text,'-',''),1,6));
  insert into public.support_tickets(ticket_number,user_id,subject,category) values(v_number,auth.uid(),trim(p_subject),nullif(trim(p_category),'')) returning id into v_ticket;
  insert into public.support_messages(ticket_id,sender_id,body) values(v_ticket,auth.uid(),trim(p_message));
  return v_ticket;
end; $$;

grant execute on function public.set_campaign_paused(uuid,boolean) to authenticated;
grant execute on function public.delete_campaign_draft(uuid) to authenticated;
grant execute on function public.create_support_ticket(text,text,text) to authenticated;
commit;
