-- Private storage for tasker video/photo evidence.
begin;
insert into storage.buckets(id,name,public,file_size_limit,allowed_mime_types)
values('task-proofs','task-proofs',false,104857600,array['image/jpeg','image/png','image/webp','video/mp4','video/webm','video/quicktime'])
on conflict(id) do update set public=false,file_size_limit=104857600,allowed_mime_types=excluded.allowed_mime_types;

drop policy if exists task_proofs_owner_upload on storage.objects;
create policy task_proofs_owner_upload on storage.objects
for insert to authenticated
with check(bucket_id='task-proofs' and (storage.foldername(name))[1]=auth.uid()::text);

drop policy if exists task_proofs_owner_read on storage.objects;
create policy task_proofs_owner_read on storage.objects
for select to authenticated
using(bucket_id='task-proofs' and ((storage.foldername(name))[1]=auth.uid()::text or public.has_role(array['super_admin','task_uploader','manager']::public.app_role[])));

commit;
