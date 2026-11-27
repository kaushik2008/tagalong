-- Live notifications inbox.
-- Adds the notifications table to Realtime, so the bell in the app updates
-- the moment someone invites you instead of on the next 20-second reload.
-- Row-level security already limits each student to their own notifications,
-- and Realtime follows the same rule.

do $$
begin
  if exists (select 1 from pg_publication where pubname = 'supabase_realtime')
     and not exists (
       select 1 from pg_publication_tables
       where pubname = 'supabase_realtime'
         and schemaname = 'public' and tablename = 'notifications')
  then
    alter publication supabase_realtime add table public.notifications;
  end if;
end;
$$;
