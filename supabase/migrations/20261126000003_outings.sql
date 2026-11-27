-- TagAlong outings: the feed, and posting, editing, cancelling, joining and
-- leaving. Each function checks its own rules, so the app cannot skip them.
--
-- Functions the app calls (supabase.rpc):
--   feed_outings()            F4  feed and map, every filter in one query
--   create_outing()           F2  one outing, or a 4-week repeating series
--   update_outing()           F2  one date or the whole series (host only)
--   cancel_outing()           F2  one date or the whole series (host only)
--   join_outing()             F5  hard limit checked under a row lock
--   leave_outing()            F5
--   respond_join_request()    F9  host accepts or declines a request
--   hosted_count()            F7  trust signal
-- The app reads single outings and profile lists from the outing_cards view.

-- Repeating outings keep their local time of day across daylight saving.
create function private.app_time_zone()
returns text
language sql immutable
set search_path = ''
as $$ select 'America/Los_Angeles' $$;

-- Straight-line distance in miles (haversine).
create function private.miles_between(
  lat1 double precision, lng1 double precision,
  lat2 double precision, lng2 double precision)
returns double precision
language sql immutable
set search_path = ''
as $$
  select 2 * 3958.8 * asin(sqrt(
    power(sin(radians(lat2 - lat1) / 2), 2)
    + cos(radians(lat1)) * cos(radians(lat2))
      * power(sin(radians(lng2 - lng1) / 2), 2)));
$$;

create function private.going_count(p_outing_id uuid)
returns integer
language sql stable security definer
set search_path = ''
as $$
  select count(*)::integer from public.outing_members m
  where m.outing_id = p_outing_id and m.status = 'joined';
$$;

-- How many outings someone has hosted. A repeating series counts once.
-- Shown on outing pages as a trust signal, so it counts every outing, not
-- just the ones the caller can see.
create function public.hosted_count(p_user_id uuid)
returns integer
language sql stable security definer
set search_path = ''
as $$
  select count(distinct coalesce(o.series_id, o.id))::integer
  from public.outings o
  where o.host_id = p_user_id and o.status = 'active';
$$;

-- ---- outing_cards ---------------------------------------------------------
-- Everything a card or outing page shows, in one row. security_invoker makes
-- the view run with the caller's permissions, so the visibility rule on
-- outings decides which rows come back.

create view public.outing_cards
with (security_invoker = true)
as
select
  o.id,
  o.host_id,
  o.what,
  o.category,
  o.place_name,
  o.place_address,
  o.lat,
  o.lng,
  o.starts_at,
  o.expected_size,
  o.hard_limit,
  o.requires_approval,
  o.is_public,
  o.share_with_friends,
  o.estimated_cost,
  o.repeat_days,
  o.series_id,
  o.status,
  o.created_at,
  h.name as host_name,
  h.year as host_year,
  h.avatar_url as host_avatar_url,
  public.hosted_count(o.host_id) as host_hosted_count,
  m.going_count,
  -- Null when there is no hard limit.
  case when o.hard_limit then greatest(o.expected_size - m.going_count, 0) end
    as spots_left,
  m.friends_going,
  -- 'joined', 'requested', 'left', or null if you never joined.
  m.my_status,
  -- The first three people going, host first, for the avatar stack.
  coalesce((
    select jsonb_agg(
      jsonb_build_object('id', u.id, 'name', u.name, 'avatar_url', u.avatar_url)
      order by p.is_host desc, p.joined_at)
    from (
      select om.user_id, om.joined_at, om.user_id = o.host_id as is_host
      from public.outing_members om
      where om.outing_id = o.id and om.status = 'joined'
      order by (om.user_id = o.host_id) desc, om.joined_at
      limit 3
    ) p
    join public.users u on u.id = p.user_id
  ), '[]'::jsonb) as going_preview
from public.outings o
join public.users h on h.id = o.host_id
cross join lateral (
  select
    count(*) filter (where om.status = 'joined')::integer as going_count,
    count(*) filter (
      where om.status = 'joined'
        and private.are_friends(om.user_id, (select auth.uid()))
    )::integer as friends_going,
    max(om.status::text) filter (where om.user_id = (select auth.uid()))
      as my_status
  from public.outing_members om
  where om.outing_id = o.id
) m;

-- ---- feed_outings ---------------------------------------------------------
-- The feed and the map. Tab, time window, categories, "Friends going" and
-- the sort all run in this one query. Outings drop out 2 hours after they
-- start. Runs as the caller, so the visibility rule applies.
--
--   p_tab         'explore' (public outings) or 'friends_groups'
--   p_from/p_to   time chip as a window: Tonight = 5 PM to midnight, etc.
--   p_sort        'soonest' or 'nearest' (needs p_lat and p_lng)

create function public.feed_outings(
  p_tab text default 'explore',
  p_from timestamptz default null,
  p_to timestamptz default null,
  p_categories public.outing_category[] default null,
  p_friends_going boolean default false,
  p_sort text default 'soonest',
  p_lat double precision default null,
  p_lng double precision default null)
returns setof jsonb
language sql stable
set search_path = ''
as $$
  select to_jsonb(c) || jsonb_build_object('distance_miles', d.miles)
  from public.outing_cards c
  cross join lateral (
    select case when p_lat is not null and p_lng is not null
      then private.miles_between(p_lat, p_lng, c.lat, c.lng) end as miles
  ) d
  where c.status = 'active'
    and c.starts_at > now() - interval '2 hours'
    and c.is_public = (p_tab = 'explore')
    and (p_from is null or c.starts_at >= p_from)
    and (p_to is null or c.starts_at < p_to)
    and (p_categories is null
         or cardinality(p_categories) = 0
         or c.category = any (p_categories))
    and (not p_friends_going or c.friends_going > 0)
  order by
    case when p_sort = 'nearest' then d.miles end nulls last,
    c.starts_at;
$$;

-- ---- Posting and editing --------------------------------------------------

-- Rules shared by create_outing and update_outing.
create function private.check_outing_input(
  p_host_id uuid,
  p_what text,
  p_place_name text,
  p_expected_size integer,
  p_estimated_cost numeric,
  p_is_public boolean,
  p_share_with_friends boolean,
  p_friend_ids uuid[],
  p_group_ids uuid[],
  p_repeat_days smallint[])
returns void
language plpgsql stable security definer
set search_path = ''
as $$
begin
  if char_length(btrim(coalesce(p_what, ''))) = 0 then
    raise exception 'Say what you''re doing.';
  end if;
  if char_length(btrim(p_what)) > 100 then
    raise exception 'Keep it under 100 characters.';
  end if;
  if char_length(btrim(coalesce(p_place_name, ''))) = 0 then
    raise exception 'Add a place.';
  end if;
  if p_expected_size is null or p_expected_size not between 2 and 20 then
    raise exception 'Group size is 2 to 20.';
  end if;
  if p_estimated_cost is not null and p_estimated_cost not between 0 and 999.99 then
    raise exception 'Cost must be between $0.01 and $999.99.';
  end if;
  if not (p_repeat_days <@ array[1, 2, 3, 4, 5, 6, 7]::smallint[]) then
    raise exception 'Repeat days are 1 (Monday) to 7 (Sunday).';
  end if;

  if p_is_public then
    -- Never quietly turn a narrower choice into a public outing.
    if p_share_with_friends
       or cardinality(p_friend_ids) > 0
       or cardinality(p_group_ids) > 0 then
      raise exception 'Everyone can''t be combined with friends or groups.';
    end if;
  elsif not p_share_with_friends
        and cardinality(p_friend_ids) = 0
        and cardinality(p_group_ids) = 0 then
    raise exception 'Choose who sees it.';
  end if;

  if exists (
    select 1 from unnest(p_friend_ids) as f (id)
    where not private.are_friends(p_host_id, f.id)
  ) then
    raise exception 'You can only pick people who are your friends.';
  end if;
  if exists (
    select 1 from unnest(p_group_ids) as g (id)
    where not private.is_group_member(g.id, p_host_id)
  ) then
    raise exception 'You can only share with groups you''re in.';
  end if;
end;
$$;

-- Replaces who an outing is shared with.
create function private.set_outing_audience(
  p_outing_id uuid, p_friend_ids uuid[], p_group_ids uuid[])
returns void
language plpgsql security definer
set search_path = ''
as $$
begin
  delete from public.outing_recipients where outing_id = p_outing_id;
  delete from public.outing_groups where outing_id = p_outing_id;
  insert into public.outing_recipients (outing_id, user_id)
    select p_outing_id, f.id from (select distinct unnest(p_friend_ids) as id) f;
  insert into public.outing_groups (outing_id, group_id)
    select p_outing_id, g.id from (select distinct unnest(p_group_ids) as id) g;
end;
$$;

-- Posts an outing and returns its id. With repeat days it creates one outing
-- for each matching date over the next 4 weeks, linked by series_id, and
-- returns the first. Each date has its own attendee list.
create function public.create_outing(
  p_what text,
  p_category public.outing_category,
  p_place_name text,
  p_lat double precision,
  p_lng double precision,
  p_starts_at timestamptz,
  p_expected_size integer,
  p_place_address text default '',
  p_hard_limit boolean default false,
  p_requires_approval boolean default false,
  p_is_public boolean default true,
  p_share_with_friends boolean default false,
  p_friend_ids uuid[] default '{}',
  p_group_ids uuid[] default '{}',
  p_estimated_cost numeric default null,
  p_repeat_days smallint[] default '{}')
returns uuid
language plpgsql security definer
set search_path = ''
as $$
declare
  v_uid uuid := private.current_user_id();
  v_tz text := private.app_time_zone();
  v_friend_ids uuid[] := coalesce(p_friend_ids, '{}');
  v_group_ids uuid[] := coalesce(p_group_ids, '{}');
  v_repeat smallint[] := coalesce(p_repeat_days, '{}');
  v_series_id uuid;
  v_local timestamp;
  v_when timestamptz;
  v_id uuid;
  v_first_id uuid;
begin
  perform private.check_outing_input(
    v_uid, p_what, p_place_name, p_expected_size, p_estimated_cost,
    p_is_public, p_share_with_friends, v_friend_ids, v_group_ids, v_repeat);
  if p_starts_at is null or p_starts_at <= now() then
    raise exception 'Pick a time in the future.';
  end if;

  -- "All friends" already includes any specific friends.
  if p_share_with_friends then
    v_friend_ids := '{}';
  end if;
  if cardinality(v_repeat) > 0 then
    v_series_id := gen_random_uuid();
  end if;

  for i in 0 .. (case when v_series_id is null then 0 else 27 end) loop
    v_local := (p_starts_at at time zone v_tz) + make_interval(days => i);
    v_when := v_local at time zone v_tz;
    continue when v_series_id is not null
      and not (extract(isodow from v_local)::smallint = any (v_repeat));
    continue when v_when <= now();

    insert into public.outings (
      host_id, what, category, place_name, place_address, lat, lng, starts_at,
      expected_size, hard_limit, requires_approval, is_public,
      share_with_friends, estimated_cost, repeat_days, series_id)
    values (
      v_uid, btrim(p_what), p_category, btrim(p_place_name),
      btrim(coalesce(p_place_address, '')), p_lat, p_lng, v_when,
      p_expected_size, coalesce(p_hard_limit, false),
      coalesce(p_requires_approval, false), p_is_public,
      p_share_with_friends, p_estimated_cost, v_repeat, v_series_id)
    returning id into v_id;

    -- The host is the first person going.
    insert into public.outing_members (outing_id, user_id, status)
    values (v_id, v_uid, 'joined');
    perform private.set_outing_audience(v_id, v_friend_ids, v_group_ids);

    v_first_id := coalesce(v_first_id, v_id);
  end loop;

  if v_first_id is null then
    raise exception 'None of those days fall in the next 4 weeks.';
  end if;
  return v_first_id;
end;
$$;

-- Edits an outing. Host only. With p_whole_series, every upcoming date of a
-- repeating outing gets the new details and time of day but keeps its date.
create function public.update_outing(
  p_outing_id uuid,
  p_what text,
  p_category public.outing_category,
  p_place_name text,
  p_lat double precision,
  p_lng double precision,
  p_starts_at timestamptz,
  p_expected_size integer,
  p_place_address text default '',
  p_hard_limit boolean default false,
  p_requires_approval boolean default false,
  p_is_public boolean default true,
  p_share_with_friends boolean default false,
  p_friend_ids uuid[] default '{}',
  p_group_ids uuid[] default '{}',
  p_estimated_cost numeric default null,
  p_whole_series boolean default false)
returns void
language plpgsql security definer
set search_path = ''
as $$
declare
  v_uid uuid := private.current_user_id();
  v_tz text := private.app_time_zone();
  v_friend_ids uuid[] := coalesce(p_friend_ids, '{}');
  v_group_ids uuid[] := coalesce(p_group_ids, '{}');
  v_target public.outings;
  v_row public.outings;
  v_going integer;
begin
  select * into v_target from public.outings where id = p_outing_id for update;
  if not found or v_target.host_id <> v_uid then
    raise exception 'Only the host can edit this.' using errcode = '42501';
  end if;
  if v_target.status <> 'active' then
    raise exception 'This outing was cancelled.';
  end if;
  perform private.check_outing_input(
    v_uid, p_what, p_place_name, p_expected_size, p_estimated_cost,
    p_is_public, p_share_with_friends, v_friend_ids, v_group_ids,
    v_target.repeat_days);
  if p_starts_at is null then
    raise exception 'Pick a date and time.';
  end if;
  if p_share_with_friends then
    v_friend_ids := '{}';
  end if;

  for v_row in
    select * from public.outings o
    where o.id = p_outing_id
       or (coalesce(p_whole_series, false)
           and v_target.series_id is not null
           and o.series_id = v_target.series_id
           and o.status = 'active'
           and o.starts_at > now())
    for update
  loop
    v_going := private.going_count(v_row.id);
    if coalesce(p_hard_limit, false) and p_expected_size < v_going then
      raise exception '% people are already going. Raise the limit.', v_going;
    end if;

    update public.outings o set
      what = btrim(p_what),
      category = p_category,
      place_name = btrim(p_place_name),
      place_address = btrim(coalesce(p_place_address, '')),
      lat = p_lat,
      lng = p_lng,
      starts_at = case
        when o.id = p_outing_id then p_starts_at
        else ((o.starts_at at time zone v_tz)::date
              + (p_starts_at at time zone v_tz)::time) at time zone v_tz
      end,
      expected_size = p_expected_size,
      hard_limit = coalesce(p_hard_limit, false),
      requires_approval = coalesce(p_requires_approval, false),
      is_public = p_is_public,
      share_with_friends = p_share_with_friends,
      estimated_cost = p_estimated_cost
    where o.id = v_row.id;

    perform private.set_outing_audience(v_row.id, v_friend_ids, v_group_ids);
  end loop;
end;
$$;

-- Cancels one date, or every upcoming date of a series. Host only.
-- Everyone who joined gets an in-app notice.
create function public.cancel_outing(
  p_outing_id uuid,
  p_whole_series boolean default false)
returns void
language plpgsql security definer
set search_path = ''
as $$
declare
  v_uid uuid := private.current_user_id();
  v_target public.outings;
  v_ids uuid[];
begin
  select * into v_target from public.outings where id = p_outing_id for update;
  if not found or v_target.host_id <> v_uid then
    raise exception 'Only the host can cancel.' using errcode = '42501';
  end if;

  select array_agg(o.id) into v_ids
  from public.outings o
  where o.status = 'active'
    and (o.id = p_outing_id
         or (coalesce(p_whole_series, false)
             and v_target.series_id is not null
             and o.series_id = v_target.series_id
             and o.starts_at > now()));
  if v_ids is null then
    return; -- already cancelled
  end if;

  update public.outings set status = 'cancelled' where id = any (v_ids);

  insert into public.notifications (outing_id, user_id, kind, channel, status)
  select m.outing_id, m.user_id, 'cancelled', 'app', 'sent'
  from public.outing_members m
  where m.outing_id = any (v_ids)
    and m.status in ('joined', 'requested')
    and m.user_id <> v_uid
  on conflict (outing_id, user_id, kind) do nothing;
end;
$$;

-- ---- Joining --------------------------------------------------------------

-- One tap to join. Returns 'joined', or 'requested' when the host approves
-- people first. The outing row is locked while the count is checked, so two
-- people can't take the last spot.
create function public.join_outing(p_outing_id uuid)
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
  return v_status;
end;
$$;

-- Leave, or withdraw a request. The host can't leave, only cancel.
create function public.leave_outing(p_outing_id uuid)
returns void
language plpgsql security definer
set search_path = ''
as $$
declare
  v_uid uuid := private.current_user_id();
begin
  if private.is_outing_host(p_outing_id, v_uid) then
    raise exception 'Hosts cancel instead of leaving.';
  end if;
  update public.outing_members
  set status = 'left'
  where outing_id = p_outing_id and user_id = v_uid and status <> 'left';
end;
$$;

-- The host accepts or declines someone who asked to join.
create function public.respond_join_request(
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
end;
$$;

-- ---- Grants ---------------------------------------------------------------

revoke all on public.outing_cards from anon, authenticated;
grant select on public.outing_cards to authenticated;
