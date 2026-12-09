-- Add the role in its own migration so PostgreSQL commits the enum value
-- before later migrations reference it in role arrays and policies.
alter type public.app_role add value if not exists 'task_uploader';
