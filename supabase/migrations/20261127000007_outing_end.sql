-- TagAlong · an outing can say when it ends
--
--   outings.ends_at        when it is over. Null when the host didn't say.
--   outings.has_end_time   false when the host gave only a last DAY and no
--                          end time (a trip from Friday to Sunday). ends_at
--                          is then the end of that day, and the app shows
--                          the dates without an end time.
--
-- Both are optional. An end time on the same day ("7:00 to 9:00 PM"), a
-- range of dates, both, or neither.
--
-- What changes with it:
--   * create_outing and update_outing take the end.
--   * An outing stays in the feed until 2 hours after it starts, or until
--     it ends if that is later (a three-day trip stays listed for three
--     days). The same moment is when joining stops.
--   * The time chips match an outing that overlaps the chip's window, so a
--     trip that started yesterday still shows under "Today".

-- ---- Columns --------------------------------------------------------------

alter table public.outings
  add column ends_at timestamptz,
  add column has_end_time boolean not null default true,
  add constraint ends_after_it_starts check (ends_at is null or ends_at > starts_at),
  add constraint lasts_at_most_a_month check (
    ends_at is null or ends_at <= starts_at + interval '31 days');

-- The moment an outing stops being listed and joinable.
create function private.listed_until(p_starts_at timestamptz, p_ends_at timestamptz)
returns timestamptz
language sql immutable
set search_path = ''
as $$
  select greatest(p_starts_at + interval '2 hours', coalesce(p_ends_at, p_starts_at));
$$;

-- Rules for the end, shared by create_outing and update_outing.
create function private.check_outing_end(
  p_starts_at timestamptz,
  p_ends_at timestamptz,
  p_repeats boolean)
returns void
language plpgsql immutable
set search_path = ''
as $$
begin
  if p_ends_at is null then
    return;
  end if;
  if p_ends_at <= p_starts_at then
    raise exception 'The end has to be after the start.';
  end if;
  if p_ends_at > p_starts_at + interval '31 days' then
    raise exception 'An outing can last up to a month.';
  end if;
  if p_repeats and p_ends_at > p_starts_at + interval '24 hours' then
    raise exception 'A repeating outing is one day each time. Take off the end date or the repeat days.';
  end if;
end;
$$;

-- ---- The card view, with the two new columns at the end ---------------------

create or replace view public.outing_cards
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
  ), '[]'::jsonb) as going_preview,
  o.ends_at,
  o.has_end_time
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

-- ---- The feed ---------------------------------------------------------------
-- Same filters and order as before. Two lines change: how long an outing
-- stays listed, and the time window now matches by overlap.

create or replace function public.feed_outings(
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
    and private.listed_until(c.starts_at, c.ends_at) > now()
    and c.is_public = (p_tab = 'explore')
    and (p_from is null or coalesce(c.ends_at, c.starts_at) >= p_from)
    and (p_to is null or c.starts_at < p_to)
    and (p_categories is null
         or cardinality(p_categories) = 0
         or c.category = any (p_categories))
    and (not p_friends_going or c.friends_going > 0)
  order by
    (c.starts_at <= now()),                              -- still to come first
    case when p_sort = 'nearest' then d.miles end nulls last,
    case when c.starts_at > now() then c.starts_at end,  -- to come: soonest first
    c.starts_at desc;                                    -- started: latest first
$$;

-- ---- Posting ------------------------------------------------------------------
-- The same function with two more arguments at the end. (Dropped first: a
-- second function with the same name would make calls ambiguous.)

drop function public.create_outing(
  text, public.outing_category, text, double precision, double precision,
  timestamptz, integer, text, boolean, boolean, boolean, boolean, uuid[],
  uuid[], numeric, smallint[]);

-- Posts an outing and returns its id. With repeat days it creates one outing
-- for each matching date over the next 4 weeks, linked by series_id, and
-- returns the first. Each date has its own attendee list, and the same
-- length as the first.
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
  p_repeat_days smallint[] default '{}',
  p_ends_at timestamptz default null,
  p_has_end_time boolean default true)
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
  v_until timestamptz;
  v_id uuid;
  v_first_id uuid;
begin
  perform private.check_outing_input(
    v_uid, p_what, p_place_name, p_expected_size, p_estimated_cost,
    p_is_public, p_share_with_friends, v_friend_ids, v_group_ids, v_repeat);
  if p_starts_at is null or p_starts_at <= now() then
    raise exception 'Pick a time in the future.';
  end if;
  perform private.check_outing_end(p_starts_at, p_ends_at, cardinality(v_repeat) > 0);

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
    -- The end moves with the date, at the same local time.
    v_until := ((p_ends_at at time zone v_tz) + make_interval(days => i))
               at time zone v_tz;

    insert into public.outings (
      host_id, what, category, place_name, place_address, lat, lng, starts_at,
      ends_at, has_end_time,
      expected_size, hard_limit, requires_approval, is_public,
      share_with_friends, estimated_cost, repeat_days, series_id)
    values (
      v_uid, btrim(p_what), p_category, btrim(p_place_name),
      btrim(coalesce(p_place_address, '')), p_lat, p_lng, v_when,
      v_until, coalesce(p_has_end_time, true),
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

-- ---- Editing ------------------------------------------------------------------

drop function public.update_outing(
  uuid, text, public.outing_category, text, double precision,
  double precision, timestamptz, integer, text, boolean, boolean, boolean,
  boolean, uuid[], uuid[], numeric, boolean);

-- Edits an outing. Host only. With p_whole_series, every upcoming date of a
-- repeating outing gets the new details, time of day and length but keeps
-- its date.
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
  p_whole_series boolean default false,
  p_ends_at timestamptz default null,
  p_has_end_time boolean default true)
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
  v_start timestamptz;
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
  perform private.check_outing_end(
    p_starts_at, p_ends_at, cardinality(v_target.repeat_days) > 0);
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

    -- The edited date takes the new start as given; the others keep their
    -- date and take its time of day.
    v_start := case
      when v_row.id = p_outing_id then p_starts_at
      else ((v_row.starts_at at time zone v_tz)::date
            + (p_starts_at at time zone v_tz)::time) at time zone v_tz
    end;

    update public.outings o set
      what = btrim(p_what),
      category = p_category,
      place_name = btrim(p_place_name),
      place_address = btrim(coalesce(p_place_address, '')),
      lat = p_lat,
      lng = p_lng,
      starts_at = v_start,
      -- As long after its start as the edited one.
      ends_at = v_start + (p_ends_at - p_starts_at),
      has_end_time = coalesce(p_has_end_time, true),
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

-- ---- Joining ------------------------------------------------------------------
-- As before, except for when an outing counts as over.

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
  if private.listed_until(v_outing.starts_at, v_outing.ends_at) <= now() then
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

-- ---- Who may call what ------------------------------------------------------
-- The two re-created functions start out callable by everyone, so repeat
-- the rule from the earlier migrations: signed-in students may call the
-- app's functions, signed-out visitors nothing, and the server-only ones
-- stay server-only.

revoke execute on all functions in schema public from public, anon, authenticated;
grant execute on all functions in schema public to authenticated, service_role;

revoke execute on function public.queue_outing_notifications(uuid, uuid) from authenticated;
revoke execute on function public.claim_request_notifications(uuid, uuid) from authenticated;
revoke execute on function public.handle_new_user() from authenticated;
