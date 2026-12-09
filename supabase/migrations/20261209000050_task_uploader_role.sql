-- Add the dedicated Task Uploader staff role.
alter type public.app_role add value if not exists 'task_uploader';
