-- TagAlong outing alerts (F12) and the final lock-down of who may call what.
--
--   queue_outing_notifications()  called by the notify-outing Edge Function
--   claim_device_sms_targets()    called by the app in free (device) mode
--
-- Flow: the host posts, the app calls the notify-outing Edge Function, which
-- calls queue_outing_notifications() to decide who is told and how, then
-- sends the pushes, texts and calls and marks each row sent or failed.

-- "tonight 8:00 PM", "tomorrow 10:00 AM", "Sat, Dec 5 2:00 PM"
create function private.when_phrase(p_at timestamptz)
returns text
language sql stable
set search_path = ''
as $$
  with t as (
    select p_at at time zone private.app_time_zone() as local,
           (now() at time zone private.app_time_zone())::date as today
  )
  select case
      when t.local::date = t.today and extract(hour from t.local) >= 17 then 'tonight'
      when t.local::date = t.today then 'today'
      when t.local::date = t.today + 1 then 'tomorrow'
      else to_char(t.local, 'FMDy, Mon FMDD')
    end || ' ' || to_char(t.local, 'FMHH12:MI AM')
  from t;
$$;

-- "Kaushik invited you: Boba run on Telegraph, tonight 8:00 PM at Asha Tea
-- House. Open TagAlong to join. Reply STOP to opt out."
create function private.invite_text(p_outing public.outings)
returns text
language sql stable security definer
set search_path = ''
as $$
  select format(
    '%s invited you: %s, %s at %s. Open TagAlong to join. Reply STOP to opt out.',
    split_part(h.name, ' ', 1),
    p_outing.what,
    private.when_phrase(p_outing.starts_at),
    p_outing.place_name)
  from public.users h
  where h.id = p_outing.host_id;
$$;

-- Decides who is alerted about an outing and by which channel, records one
-- queued notification per person, and returns them for sending.
--
-- Rules, all enforced here:
--   * Public outings alert no one, so the whole campus isn't messaged.
--   * Each person once per outing, even if they're in several of its groups.
--   * Never the host, and never across a block.
--   * A repeating outing alerts only for its first date.
--   * A host can send alerts for at most 5 outings per day.
--   * Text and call need a confirmed, opted-in number; otherwise app.
--   * Quiet hours: 10 PM to 8 AM, texts and calls go out as app notifications.
--
-- Only the Edge Function (service role) may call this; p_host_id is the
-- signed-in user it verified.
create function public.queue_outing_notifications(p_outing_id uuid, p_host_id uuid)
returns jsonb
language plpgsql security definer
set search_path = ''
as $$
declare
  v_tz text := private.app_time_zone();
  v_outing public.outings;
  v_hour integer := extract(hour from now() at time zone v_tz);
  v_quiet boolean := v_hour >= 22 or v_hour < 8;
  v_sent_today integer;
begin
  select * into v_outing from public.outings where id = p_outing_id;
  if not found or v_outing.host_id <> p_host_id then
    raise exception 'Only the host can send alerts.' using errcode = '42501';
  end if;

  if v_outing.status <> 'active' then
    return jsonb_build_object('skipped', 'cancelled', 'recipients', '[]'::jsonb);
  end if;
  if v_outing.is_public then
    return jsonb_build_object('skipped', 'public', 'recipients', '[]'::jsonb);
  end if;
  if v_outing.series_id is not null and exists (
    select 1 from public.outings o
    where o.series_id = v_outing.series_id
      and o.id <> v_outing.id
      and (o.starts_at < v_outing.starts_at
           or exists (select 1 from public.notifications n
                      where n.outing_id = o.id and n.kind = 'invite'))
  ) then
    return jsonb_build_object('skipped', 'series', 'recipients', '[]'::jsonb);
  end if;

  select count(distinct n.outing_id) into v_sent_today
  from public.notifications n
  join public.outings o on o.id = n.outing_id
  where o.host_id = p_host_id
    and n.kind = 'invite'
    and n.outing_id <> p_outing_id
    and (n.created_at at time zone v_tz)::date = (now() at time zone v_tz)::date;
  if v_sent_today >= 5 then
    return jsonb_build_object('skipped', 'daily_limit', 'recipients', '[]'::jsonb);
  end if;

  with audience as (
    select private.friend_ids(p_host_id) as user_id
    where v_outing.share_with_friends
    union
    select r.user_id from public.outing_recipients r
    where r.outing_id = p_outing_id
    union
    select gm.user_id
    from public.outing_groups og
    join public.group_members gm on gm.group_id = og.group_id
    where og.outing_id = p_outing_id
  )
  insert into public.notifications (outing_id, user_id, kind, channel, status)
  select
    p_outing_id,
    u.id,
    'invite',
    case
      when u.notify_channel = 'app' then 'app'
      when v_quiet or u.phone is null or u.phone_verified_at is null
           or u.sms_opt_in_at is null then 'app'
      else u.notify_channel
    end::public.notify_channel,
    'queued'
  from audience a
  join public.users u on u.id = a.user_id
  where a.user_id <> p_host_id
    and not private.is_blocked_between(a.user_id, p_host_id)
  on conflict (outing_id, user_id, kind) do nothing;

  return jsonb_build_object(
    'message', private.invite_text(v_outing),
    'title', v_outing.what,
    'recipients', coalesce((
      select jsonb_agg(jsonb_build_object(
        'notification_id', n.id,
        'user_id', n.user_id,
        'channel', n.channel,
        'phone', u.phone,
        'push_token', u.push_token))
      from public.notifications n
      join public.users u on u.id = n.user_id
      where n.outing_id = p_outing_id
        and n.kind = 'invite'
        and n.status = 'queued'
    ), '[]'::jsonb));
end;
$$;

-- Free mode: with no Twilio account, the host's own phone sends the texts.
-- Returns the invite text and the numbers of everyone still waiting on a
-- text for this outing, and marks those as sent so they are handed out once.
-- This is the only place a phone number leaves the database, and only to the
-- host of an outing that person was invited to; the opt-in screen says so.
create function public.claim_device_sms_targets(p_outing_id uuid)
returns jsonb
language plpgsql security definer
set search_path = ''
as $$
declare
  v_uid uuid := private.current_user_id();
  v_outing public.outings;
  v_phones text[];
begin
  select * into v_outing from public.outings where id = p_outing_id;
  if not found or v_outing.host_id <> v_uid then
    raise exception 'Only the host can send alerts.' using errcode = '42501';
  end if;

  with claimed as (
    update public.notifications n
    set status = 'sent', provider_id = 'device'
    where n.outing_id = p_outing_id
      and n.kind = 'invite'
      and n.channel = 'text'
      and n.status = 'queued'
    returning n.user_id
  )
  select array_agg(u.phone) into v_phones
  from claimed c
  join public.users u on u.id = c.user_id
  where u.phone is not null;

  return jsonb_build_object(
    'message', private.invite_text(v_outing),
    'phones', to_jsonb(coalesce(v_phones, '{}'::text[])));
end;
$$;

-- ---- Who may call what ----------------------------------------------------
-- Postgres lets everyone execute a new function by default. Take that away,
-- then allow signed-in students to call the app's functions. Signed-out
-- visitors (anon) can call nothing.

revoke execute on all functions in schema public from public, anon, authenticated;
grant execute on all functions in schema public to authenticated, service_role;

-- Server-only: the notify-outing Edge Function and the sign-up trigger.
revoke execute on function public.queue_outing_notifications(uuid, uuid) from authenticated;
revoke execute on function public.handle_new_user() from authenticated;

-- A function added in a later migration starts out callable by everyone
-- again, so end that migration with the same revoke and grant.
