-- Three more kinds of notification, for "approve requests" (F9):
--   join_request      to the host:   someone asked to join their outing
--   request_accepted  to the asker:  the host said yes
--   request_declined  to the asker:  the host said no
--
-- Postgres won't let a new enum value be used in the transaction that adds
-- it, so the functions that write these are in the next migration.

alter type public.notification_kind add value if not exists 'join_request';
alter type public.notification_kind add value if not exists 'request_accepted';
alter type public.notification_kind add value if not exists 'request_declined';
