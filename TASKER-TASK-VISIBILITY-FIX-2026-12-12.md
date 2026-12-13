# Tasker task visibility fix

Migration: `supabase/migrations/20261212000600_show_all_eligible_platform_tasks.sql`

This replaces the fixed five-task daily feed with a live query of all active, unexpired platform tasks eligible for the tasker's current subscription. The five-task daily limit remains enforced atomically when a task is claimed. Tasks published after a tasker's page/feed was first loaded are therefore included on refresh, without allocating only five task IDs in advance.

Apply this migration to the connected Supabase project before expecting the production Tasker site to show newly created tasks. Then refresh the Tasker Earn page. Starter subscribers see tasks with audience tier `all`; Premium subscribers see both `all` and `premium` tasks.

The task uploader still creates tasks with a 24-hour expiry. A task that has expired, is paused/draft, has exhausted its quantity, or is Premium-only for a Starter user will not appear.
