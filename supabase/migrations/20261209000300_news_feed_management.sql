begin;
-- Allow the designated content team to manage editorial content.
drop policy if exists news_posts_published_read on public.news_posts;
create policy news_posts_published_read on public.news_posts for select
using (status='published' or public.has_role(array['super_admin','manager','support_admin','task_uploader']::public.app_role[]));
drop policy if exists news_posts_staff_manage on public.news_posts;
create policy news_posts_staff_manage on public.news_posts for all
using (public.has_role(array['super_admin','manager','support_admin','task_uploader']::public.app_role[]))
with check (public.has_role(array['super_admin','manager','support_admin','task_uploader']::public.app_role[]));
create index if not exists news_posts_published_idx on public.news_posts(status,published_at desc);
commit;
