-- Notifications for "approve requests" (F9).
--
--   * Someone asks to join your outing      -> you (the host) are told.
--   * The host accepts or declines a request -> the person who asked is told.
--
-- The rows are written by the same functions that record the request and
-- the answer (join_outing, respond_join_request), so the inbox is right even
-- if nothing else runs. The phone notification is sent afterwards by the
-- notify-request Edge Function, which the app calls and which asks
-- claim_request_notifications() what there is to send.

-- Who caused the notification: the person who asked, or the host who
-- answered. Empty for invitations and cancellations.
alter table public.notifications
  add column actor_id uuid references public.users (id) on delete cascade;

-- ---- Asking to join --------------------------------------------------------

-- As before, plus: a new request tells the host.
create or replace function public.join_outing(p_outing_id uuid)
returns public.member_status
language plpgsql security definer
set search_path = ''
as $$
declare
  v_uid uuid := private.current_user_id();
  v_outing public.outings;
  v_current public.member_status;
  v_status public.member_status;
begin
  select * into v_outing from public.outings where id = p_outing_id for update;
  -- Same answer whether it doesn't exist or just isn't shared with you.
  if not found or not private.can_see_outing(v_outing, v_uid) then
    raise exception 'This outing isn''t shared with you.' using errcode = '42501';
  end if;
  if v_outing.status <> 'active' then
    raise exception 'This outing was cancelled.';
  end if;
  if v_outing.starts_at <= now() - interval '2 hours' then
    raise exception 'This outing is over.';
  end if;

  select m.status into v_current from public.outing_members m
  where m.outing_id = p_outing_id and m.user_id = v_uid;
  if v_current = 'joined' then
    return 'joined';
  end if;

  if v_outing.requires_approval then
    v_status := 'requested';
  else
    if v_outing.hard_limit
       and private.going_count(p_outing_id) >= v_outing.expected_size then
      raise exception 'This outing is full.';
    end if;
    v_status := 'joined';
  end if;

  insert into public.outing_members (outing_id, user_id, status)
  values (p_outing_id, v_uid, v_status)
  on conflict (outing_id, user_id)
  do update set status = excluded.status, joined_at = now();

  -- Tell the host. There is one such row per outing: when another person
  -- asks, it comes back as new with their name on it. Who is still waiting
  -- is read from outing_members; this row lights the bell and queues the
  -- phone notification.
  if v_status = 'requested' and v_current is distinct from 'requested' then
    insert into public.notifications
      (outing_id, user_id, kind, channel, status, actor_id)
    values (p_outing_id, v_outing.host_id, 'join_request', 'app', 'queued', v_uid)
    on conflict (outing_id, user_id, kind) do update
      set actor_id = excluded.actor_id,
          status = 'queued',
          provider_id = null,
          read_at = null,
          created_at = now();
  end if;
  return v_status;
end;
$$;

-- As before, plus: taking a request back stops the host being told about it.
create or replace function public.leave_outing(p_outing_id uuid)
returns void
language plpgsql security definer
set search_path = ''
as $$
declare
  v_uid uuid := private.current_user_id();
  v_was public.member_status;
begin
  if private.is_outing_host(p_outing_id, v_uid) then
    raise exception 'Hosts cancel instead of leaving.';
  end if;
  select m.status into v_was from public.outing_members m
  where m.outing_id = p_outing_id and m.user_id = v_uid;

  update public.outing_members
  set status = 'left'
  where outing_id = p_outing_id and user_id = v_uid and status <> 'left';

  if v_was = 'requested' then
    update public.notifications
    set status = 'sent', read_at = coalesce(read_at, now())
    where outing_id = p_outing_id and kind = 'join_request' and actor_id = v_uid;
  end if;
end;
$$;

-- ---- Answering -------------------------------------------------------------

-- As before, plus: the person who asked is told the answer.
create or replace function public.respond_join_request(
  p_outing_id uuid, p_user_id uuid, p_accept boolean)
returns void
language plpgsql security definer
set search_path = ''
as $$
declare
  v_uid uuid := private.current_user_id();
  v_outing public.outings;
begin
  select * into v_outing from public.outings where id = p_outing_id for update;
  if not found or v_outing.host_id <> v_uid then
    raise exception 'Only the host can answer requests.' using errcode = '42501';
  end if;
  if p_accept
     and v_outing.hard_limit
     and private.going_count(p_outing_id) >= v_outing.expected_size then
    raise exception 'This outing is full.';
  end if;
  update public.outing_members
  set status = case when p_accept then 'joined' else 'left' end::public.member_status,
      joined_at = now()
  where outing_id = p_outing_id and user_id = p_user_id and status = 'requested';
  if not found then
    raise exception 'That request is no longer waiting.';
  end if;

  -- If they ask again later and get another answer, the same row comes back
  -- as new.
  insert into public.notifications
    (outing_id, user_id, kind, channel, status, actor_id)
  values (
    p_outing_id, p_user_id,
    (case when p_accept then 'request_accepted' else 'request_declined' end)
      ::public.notification_kind,
    'app', 'queued', v_uid)
  on conflict (outing_id, user_id, kind) do update
    set actor_id = excluded.actor_id,
        status = 'queued',
        provider_id = null,
        read_at = null,
        created_at = now();
end;
$$;

-- ---- Phone notifications ---------------------------------------------------

-- What to push for the thing p_actor_id just did on this outing: asked to
-- join (the host is told) or answered a request (the asker is told). Each
-- notification is handed out once. Returns
--   [{notification_id, user_id, kind, push_token, title, body}]
--
-- Only the notify-request Edge Function (service role) may call this;
-- p_actor_id is the signed-in user it verified.
create function public.claim_request_notifications(p_outing_id uuid, p_actor_id uuid)
returns jsonb
language plpgsql security definer
set search_path = ''
as $$
declare
  v_what text;
  v_actor text;
  v_result jsonb;
begin
  select o.what into v_what from public.outings o where o.id = p_outing_id;
  if not found then
    return '[]'::jsonb;
  end if;
  select split_part(u.name, ' ', 1) into v_actor
  from public.users u where u.id = p_actor_id;

  with claimed as (
    update public.notifications n
    set status = 'sent'
    where n.outing_id = p_outing_id
      and n.actor_id = p_actor_id
      and n.kind in ('join_request', 'request_accepted', 'request_declined')
      and n.status = 'queued'
    returning n.id, n.user_id, n.kind
  )
  select coalesce(jsonb_agg(jsonb_build_object(
    'notification_id', c.id,
    'user_id', c.user_id,
    'kind', c.kind,
    'push_token', u.push_token,
    'title', v_what,
    'body', case c.kind
      when 'join_request' then
        format('%s asked to join. Open TagAlong to answer.', v_actor)
      when 'request_accepted' then
        format('%s accepted your request. You''re going.', v_actor)
      else
        format('%s declined your request.', v_actor)
    end)), '[]'::jsonb)
  into v_result
  from claimed c
  join public.users u on u.id = c.user_id;

  return v_result;
end;
$$;

-- ---- Who may call what ------------------------------------------------------
-- A new function starts out callable by everyone, so repeat the rule from
-- the alerts migration: signed-in students may call the app's functions,
-- signed-out visitors nothing, and these three are for the server only.

revoke execute on all functions in schema public from public, anon, authenticated;
grant execute on all functions in schema public to authenticated, service_role;

revoke execute on function public.queue_outing_notifications(uuid, uuid) from authenticated;
revoke execute on function public.claim_request_notifications(uuid, uuid) from authenticated;
revoke execute on function public.handle_new_user() from authenticated;
