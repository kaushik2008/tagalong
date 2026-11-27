-- Optional demo data, so the feed isn't empty at the showcase.
--
-- Ten made-up students, two groups and fourteen outings across all eight
-- categories, timed relative to "now" so Today, Tomorrow and This weekend
-- always have something. Run it once, in the Supabase SQL editor or with
-- `supabase db reset` locally. Running it again does nothing.
--
-- The demo students can't sign in (they have no Google account). You see
-- their public outings in Explore, and their group outings after joining
-- with a code:   Unit 2, Floor 4 = K7PQ2X     Showcase = SHOW26
--
-- To remove everything this file added:
--   delete from public.groups where invite_code in ('K7PQ2X', 'SHOW26');
--   delete from auth.users where email like 'tagalong.demo.%@berkeley.edu';

-- Today (plus p_days) at a local time. If that has already passed, a time
-- shortly from now, so nothing is seeded in the past.
create or replace function pg_temp.demo_at(p_days integer, p_time time)
returns timestamptz language sql stable as $$
  select case
    when w.wanted > now() + interval '20 minutes' then w.wanted
    else date_trunc('hour', now()) + interval '2 hours'
  end
  from (
    select (((now() at time zone 'America/Los_Angeles')::date + p_days) + p_time)
           at time zone 'America/Los_Angeles' as wanted
  ) w;
$$;

-- The next time that weekday comes around (1 = Monday ... 7 = Sunday).
create or replace function pg_temp.demo_next(p_isodow integer, p_time time)
returns timestamptz language sql stable as $$
  select w.wanted
  from generate_series(0, 7) as d
  cross join lateral (
    select (((now() at time zone 'America/Los_Angeles')::date + d) + p_time)
           at time zone 'America/Los_Angeles' as wanted
  ) w
  where extract(isodow from (now() at time zone 'America/Los_Angeles')::date + d) = p_isodow
    and w.wanted > now() + interval '1 hour'
  order by d
  limit 1;
$$;

create or replace function pg_temp.demo_id(p_handle text)
returns uuid language sql immutable as $$
  select md5('tagalong-demo-' || p_handle)::uuid;
$$;

do $$
declare
  v_unit2 uuid;
  v_showcase uuid;
  v_outing uuid;
  r record;
begin
  if exists (select 1 from auth.users
             where email like 'tagalong.demo.%@berkeley.edu') then
    raise notice 'TagAlong demo data is already here. Nothing added.';
    return;
  end if;

  -- ---- Students ----------------------------------------------------------
  create temporary table demo_students (
    handle text primary key, name text, year text, major text
  ) on commit drop;
  insert into demo_students values
    ('maya',   'Maya Rodriguez', '2nd year', 'Data Science'),
    ('jordan', 'Jordan Lee',     '2nd year', 'Economics'),
    ('priya',  'Priya Shah',     '1st year', 'Bioengineering'),
    ('alex',   'Alex Nguyen',    '1st year', 'EECS'),
    ('sam',    'Sam Kim',        '1st year', 'Cognitive Science'),
    ('dev',    'Dev Patel',      '1st year', 'Computer Science'),
    ('elena',  'Elena Park',     '3rd year', 'Architecture'),
    ('noah',   'Noah Chen',      '2nd year', 'Mechanical Engineering'),
    ('zoe',    'Zoe Martinez',   '1st year', 'Political Science'),
    ('liam',   'Liam Okafor',    '2nd year', 'Physics');

  -- Creating the account runs the sign-up trigger, which adds the profile.
  -- The four token columns must be empty strings, not null: Supabase's
  -- sign-in service can't read accounts where they are null, which breaks
  -- the dashboard's Users page.
  insert into auth.users (id, instance_id, aud, role, email, email_confirmed_at,
                          raw_app_meta_data, raw_user_meta_data, created_at, updated_at,
                          confirmation_token, recovery_token,
                          email_change_token_new, email_change)
  select pg_temp.demo_id(s.handle), '00000000-0000-0000-0000-000000000000',
         'authenticated', 'authenticated',
         'tagalong.demo.' || s.handle || '@berkeley.edu', now(),
         '{"provider": "demo", "providers": ["demo"]}',
         jsonb_build_object('full_name', s.name), now(), now(),
         '', '', '', ''
  from demo_students s;

  update public.users u
  set year = s.year, major = s.major
  from demo_students s
  where u.id = pg_temp.demo_id(s.handle);

  -- A few of them list where else to find them. Most list nothing.
  update public.users
  set socials = '{"instagram": "tagalong.demo.maya", "linkedin": "tagalong-demo-maya"}'
  where id = pg_temp.demo_id('maya');
  update public.users
  set socials = '{"instagram": "tagalong.demo.jordan", "x": "tagalong_jordan",
                  "other": "Discord: jordan.tagalong"}'
  where id = pg_temp.demo_id('jordan');
  update public.users
  set socials = '{"tiktok": "tagalong.demo.priya"}'
  where id = pg_temp.demo_id('priya');

  -- ---- Friends -----------------------------------------------------------
  insert into public.friendships (requester_id, addressee_id, status, accepted_at)
  select pg_temp.demo_id(f.a), pg_temp.demo_id(f.b), 'accepted', now()
  from (values
    ('maya', 'jordan'), ('maya', 'priya'), ('jordan', 'priya'),
    ('alex', 'jordan'), ('alex', 'noah'), ('liam', 'zoe')
  ) as f (a, b);

  -- ---- Groups ------------------------------------------------------------
  insert into public.groups (name, invite_code, created_by)
  values ('Unit 2, Floor 4', 'K7PQ2X', pg_temp.demo_id('maya'))
  returning id into v_unit2;
  insert into public.groups (name, invite_code, created_by)
  values ('Showcase', 'SHOW26', pg_temp.demo_id('maya'))
  returning id into v_showcase;

  insert into public.group_members (group_id, user_id, role)
  select v_unit2, pg_temp.demo_id(m.handle), m.role::public.group_role
  from (values
    ('maya', 'admin'), ('jordan', 'member'), ('priya', 'member'), ('alex', 'member'),
    ('sam', 'member'), ('zoe', 'member'), ('liam', 'member')
  ) as m (handle, role);
  insert into public.group_members (group_id, user_id, role)
  values (v_showcase, pg_temp.demo_id('maya'), 'admin'),
         (v_showcase, pg_temp.demo_id('jordan'), 'member');

  -- ---- Outings -----------------------------------------------------------
  create temporary table demo_outings (
    host text, what text, category public.outing_category,
    place text, address text, lat double precision, lng double precision,
    starts_at timestamptz, size integer, hard boolean, cost numeric,
    in_unit2 boolean, going text[]
  ) on commit drop;
  insert into demo_outings values
    ('liam', 'Pickup basketball at the RSF', 'active',
     'Recreational Sports Facility', '2301 Bancroft Way', 37.8686, -122.2627,
     date_trunc('hour', now()) + interval '1 hour', 10, false, 0, false,
     array['noah', 'dev']),
    ('maya', 'Target run on Shattuck', 'errands',
     'Target Berkeley Central', '2187 Shattuck Ave', 37.8690, -122.2678,
     pg_temp.demo_at(0, '18:30'), 4, true, 0, false, array['sam']),
    ('elena', 'Dinner at Crossroads', 'food',
     'Crossroads Dining Commons', '2415 Bowditch St', 37.8672, -122.2565,
     pg_temp.demo_at(0, '19:00'), 6, false, null, false, array['zoe']),
    ('dev', 'CS 61A midterm review', 'study',
     'Moffitt Library', '4th floor', 37.8726, -122.2607,
     pg_temp.demo_at(0, '19:30'), 8, false, 0, false, array['sam', 'alex']),
    ('zoe', 'Fire trails sunset hike', 'active',
     'Big C Trailhead', 'Centennial Dr', 37.8747, -122.2484,
     pg_temp.demo_at(1, '17:00'), 8, false, 0, false, array['liam', 'priya']),
    ('noah', 'Pizza at Cheese Board', 'food',
     'Cheese Board Pizza', '1512 Shattuck Ave', 37.8800, -122.2695,
     pg_temp.demo_at(1, '18:00'), 5, false, 12, false, array['elena']),
    ('alex', 'Board games at Victory Point', 'social',
     'Victory Point Cafe', '1797 Shattuck Ave', 37.8747, -122.2686,
     pg_temp.demo_at(1, '19:00'), 6, true, 8, false, array['liam', 'zoe', 'sam']),
    ('zoe', 'Thrifting on Telegraph', 'other',
     'Mars Mercantile', '2398 Telegraph Ave', 37.8669, -122.2590,
     pg_temp.demo_at(2, '15:00'), 4, false, null, false, array['maya']),
    ('jordan', 'South Bay trip to Santana Row', 'trips',
     'Leaving from Unit 2', '2650 Haste St', 37.8659, -122.2548,
     pg_temp.demo_next(6, '10:00'), 4, true, 15, false, array['elena', 'noah']),
    ('dev', 'Movie night on the Glade', 'events',
     'Memorial Glade', 'UC Berkeley', 37.8733, -122.2590,
     pg_temp.demo_next(6, '20:00'), 15, false, 0, false,
     array['alex', 'sam', 'zoe', 'noah']),
    ('sam', 'Berkeley Bowl produce run', 'errands',
     'Berkeley Bowl', '2020 Oregon St', 37.8573, -122.2672,
     pg_temp.demo_next(7, '13:00'), 4, true, null, false, array[]::text[]),
    ('maya', 'Data 8 study session', 'study',
     'Moffitt Library', '4th floor', 37.8726, -122.2607,
     pg_temp.demo_next(7, '14:00'), 6, true, 0, false, array['alex', 'priya']),
    -- Shared with Unit 2, Floor 4 only.
    ('jordan', 'Late-night ramen run', 'food',
     'Ramen Shop', '5812 College Ave, Oakland', 37.8455, -122.2520,
     pg_temp.demo_next(5, '23:00'), 8, false, 18, true,
     array['priya', 'maya', 'sam', 'alex']),
    ('priya', 'Gym session at the RSF', 'active',
     'Recreational Sports Facility', '2301 Bancroft Way', 37.8686, -122.2627,
     pg_temp.demo_next(1, '07:00'), 4, true, 0, true, array['jordan']);

  for r in select * from demo_outings loop
    insert into public.outings (
      host_id, what, category, place_name, place_address, lat, lng, starts_at,
      expected_size, hard_limit, estimated_cost, is_public)
    values (
      pg_temp.demo_id(r.host), r.what, r.category, r.place, r.address, r.lat,
      r.lng, r.starts_at, r.size, r.hard, r.cost, not r.in_unit2)
    returning id into v_outing;

    -- The host first, then everyone else going.
    insert into public.outing_members (outing_id, user_id, joined_at)
    values (v_outing, pg_temp.demo_id(r.host), now() - interval '1 hour');
    insert into public.outing_members (outing_id, user_id)
    select v_outing, pg_temp.demo_id(g) from unnest(r.going) as g;

    if r.in_unit2 then
      insert into public.outing_groups (outing_id, group_id) values (v_outing, v_unit2);
    end if;
  end loop;

  -- A few say when they end. (Most don't: an end is optional.)
  update public.outings set ends_at = starts_at + interval '2 hours'
  where host_id = pg_temp.demo_id('dev') and what = 'CS 61A midterm review';
  update public.outings set ends_at = starts_at + interval '3 hours'
  where host_id = pg_temp.demo_id('alex') and what = 'Board games at Victory Point';
  update public.outings set ends_at = starts_at + interval '7 hours'
  where host_id = pg_temp.demo_id('jordan') and what = 'South Bay trip to Santana Row';

  raise notice 'Added TagAlong demo data: 10 students, 2 groups, 14 outings.';
end $$;
