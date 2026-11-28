-- Rule tests for the TagAlong database.
--
-- Signs in as different students and checks that the rules hold: Berkeley
-- only, private fields stay private, private outings don't leak, hard limits,
-- repeating series, groups, friends, blocks and alerts.
--
-- Run it against a project that has the migrations applied, by pasting it
-- into the Supabase SQL editor or with:  psql "$DATABASE_URL" -f rules_test.sql
-- It runs in one transaction and rolls back, so it leaves nothing behind.
-- It stops at the first rule that doesn't hold; "ROLLBACK" with no error
-- means every check passed.

begin;

create schema tests;
grant usage on schema tests to anon, authenticated, service_role;

-- A fixed id per name, so tests can refer to students without a lookup.
create function tests.id(p_name text) returns uuid
language sql immutable as $$ select md5('tagalong-test-' || p_name)::uuid $$;

-- Creates an account the way Supabase Auth does (the sign-up trigger runs).
create function tests.sign_up(p_name text, p_email text default null) returns uuid
language plpgsql as $$
begin
  insert into auth.users (id, instance_id, aud, role, email, raw_app_meta_data,
                          raw_user_meta_data, created_at, updated_at)
  values (tests.id(p_name), '00000000-0000-0000-0000-000000000000',
          'authenticated', 'authenticated',
          coalesce(p_email, 'tagalong.test.' || p_name || '@berkeley.edu'),
          '{}', jsonb_build_object('full_name', initcap(p_name) || ' Tester'),
          now(), now());
  return tests.id(p_name);
end $$;

-- Become a signed-in student, the service role, or the database owner again.
create function tests.act_as(p_name text) returns void
language plpgsql as $$
begin
  perform set_config('request.jwt.claims',
    json_build_object('sub', tests.id(p_name), 'role', 'authenticated')::text, true);
  perform set_config('role', 'authenticated', true);
end $$;

create function tests.act_as_service() returns void
language plpgsql as $$
begin
  perform set_config('request.jwt.claims', '', true);
  perform set_config('role', 'service_role', true);
end $$;

create function tests.act_as_owner() returns void
language plpgsql as $$
begin
  perform set_config('request.jwt.claims', '', true);
  perform set_config('role', 'none', true);
end $$;

-- Passes only if the statement fails with a message like p_like.
create function tests.fails(p_sql text, p_like text) returns void
language plpgsql as $$
begin
  begin
    execute p_sql;
  exception when others then
    if sqlerrm not ilike p_like then
      raise exception 'Expected an error like "%", got "%" from: %', p_like, sqlerrm, p_sql;
    end if;
    return;
  end;
  raise exception 'Expected an error like "%", but this succeeded: %', p_like, p_sql;
end $$;

-- Ids of things the tests create, by name.
create table tests.made (name text primary key, id uuid not null);
grant all on tests.made to authenticated, service_role;
create function tests.made(p_name text) returns uuid
language sql stable as $$ select id from tests.made where name = p_name $$;

-- Posts a simple outing as the current student and remembers it by name.
create function tests.post(
  p_name text,
  p_is_public boolean default true,
  p_friends boolean default false,
  p_friend_ids uuid[] default '{}',
  p_group_ids uuid[] default '{}',
  p_size integer default 4,
  p_hard_limit boolean default false,
  p_category public.outing_category default 'food',
  p_starts_in interval default '3 hours',
  p_repeat smallint[] default '{}',
  p_requires_approval boolean default false,
  p_lat double precision default 37.8696,
  p_lng double precision default -122.2590)
returns uuid language plpgsql as $$
declare v_id uuid;
begin
  v_id := public.create_outing(
    p_what => p_name, p_category => p_category, p_place_name => 'Sproul Plaza',
    p_lat => p_lat, p_lng => p_lng, p_starts_at => now() + p_starts_in,
    p_expected_size => p_size, p_hard_limit => p_hard_limit,
    p_requires_approval => p_requires_approval, p_is_public => p_is_public,
    p_share_with_friends => p_friends, p_friend_ids => p_friend_ids,
    p_group_ids => p_group_ids, p_repeat_days => p_repeat);
  insert into tests.made values (p_name, v_id);
  return v_id;
end $$;

create function tests.can_see(p_outing text) returns boolean
language sql stable as $$
  select exists (select 1 from public.outings where id = tests.made(p_outing))
$$;

grant execute on all functions in schema tests to anon, authenticated, service_role;

-- ---------------------------------------------------------------------------
-- 1. Sign-in: Berkeley accounts only, enforced on the server
-- ---------------------------------------------------------------------------
do $$
begin
  perform tests.fails(
    $q$ select tests.sign_up('outsider', 'someone@gmail.com') $q$,
    '%Only @berkeley.edu%');
  perform tests.fails(
    $q$ select tests.sign_up('lookalike', 'someone@notberkeley.edu') $q$,
    '%Only @berkeley.edu%');

  perform tests.sign_up(n) from unnest(array[
    'kaushik', 'jordan', 'priya', 'maya', 'dev', 'sam']) as n;

  assert (select count(*) from public.users) >= 6, 'sign-up creates a profile row';
  assert (select name from public.users where id = tests.id('maya')) = 'Maya Tester',
    'the name comes from the Google profile';
  assert (select year from public.users where id = tests.id('maya')) is null,
    'year is empty until profile setup';
end $$;

-- ---------------------------------------------------------------------------
-- 2. Profiles: private fields stay private; you edit only your own row
-- ---------------------------------------------------------------------------
do $$
declare v_count integer;
begin
  perform tests.act_as('maya');

  perform tests.fails($q$ select email from public.users $q$, '%permission denied%');
  perform tests.fails($q$ select phone from public.users $q$, '%permission denied%');
  perform tests.fails($q$ select push_token from public.users $q$, '%permission denied%');
  perform tests.fails($q$ select * from public.users $q$, '%permission denied%');

  assert (select count(*) from public.profiles) >= 6, 'students can see profiles';
  assert (public.get_my_profile()).email = 'tagalong.test.maya@berkeley.edu',
    'get_my_profile returns your own private fields';

  update public.profiles set year = '2nd year', major = 'Data Science'
  where id = tests.id('maya');
  get diagnostics v_count = row_count;
  assert v_count = 1, 'you can edit your own profile';

  update public.profiles set name = 'Hacked' where id = tests.id('jordan');
  get diagnostics v_count = row_count;
  assert v_count = 0, 'you cannot edit someone else''s profile';

  perform tests.fails(
    $q$ update public.users set email = 'x@berkeley.edu' where id = tests.id('maya') $q$,
    '%permission denied%');
  perform tests.fails(
    $q$ update public.users set phone = '+15105550123' where id = tests.id('maya') $q$,
    '%permission denied%');
  perform tests.fails(
    $q$ select public.set_notify_channel('text') $q$, '%Confirm a phone number first%');

  -- Tables are written through functions only.
  perform tests.fails(
    $q$ insert into public.outing_members (outing_id, user_id)
        values (gen_random_uuid(), tests.id('maya')) $q$, '%permission denied%');
  perform tests.fails(
    $q$ insert into public.friendships (requester_id, addressee_id, status)
        values (tests.id('maya'), tests.id('jordan'), 'accepted') $q$,
    '%permission denied%');
  perform tests.fails($q$ delete from public.outings $q$, '%permission denied%');

  perform tests.act_as_owner();
end $$;

-- Photo and social handles: optional, your own choice, and never a way to
-- point at somewhere else.
do $$
declare
  v_count integer;
  v_mine text := tests.id('maya') || '/1764200000000.jpg';
begin
  perform tests.act_as('maya');
  assert (select socials from public.profiles where id = tests.id('maya')) = '{}'::jsonb,
    'no handles until you add some';

  -- Any of the seven, in any combination.
  update public.profiles
  set socials = '{"instagram": "maya.r", "x": "maya_r", "other": "maya.dev"}'
  where id = tests.id('maya');
  update public.profiles
  set socials = '{"linkedin": "maya-r-1a2b", "tiktok": "maya.r", "threads": "maya.r",
                  "facebook": "maya.r.99"}'
  where id = tests.id('maya');

  perform tests.fails(
    $q$ update public.profiles set socials = '{"myspace": "maya"}'
        where id = tests.id('maya') $q$, '%socials_are_known_handles%');
  perform tests.fails(
    $q$ update public.profiles set socials = '{"instagram": "https://example.com/maya"}'
        where id = tests.id('maya') $q$, '%socials_are_known_handles%');
  perform tests.fails(
    $q$ update public.profiles set socials = '{"instagram": ""}'
        where id = tests.id('maya') $q$, '%socials_are_known_handles%');
  perform tests.fails(
    $q$ update public.profiles set socials = '{"x": 7}'
        where id = tests.id('maya') $q$, '%socials_are_known_handles%');
  perform tests.fails(
    $q$ update public.profiles set socials = '["instagram"]'
        where id = tests.id('maya') $q$, '%socials_are_known_handles%');
  perform tests.fails(
    format($q$ update public.profiles set socials = jsonb_build_object('other', %L)
               where id = tests.id('maya') $q$, repeat('a', 101)),
    '%socials_are_known_handles%');

  -- A photo is a file in your own folder; not someone else's, not a link.
  update public.profiles set photo_path = v_mine where id = tests.id('maya');
  perform tests.fails(
    format($q$ update public.profiles set photo_path = %L where id = tests.id('maya') $q$,
           tests.id('jordan') || '/1.jpg'),
    '%photo_is_in_your_own_folder%');
  perform tests.fails(
    $q$ update public.profiles set photo_path = 'https://example.com/a.jpg'
        where id = tests.id('maya') $q$, '%photo_is_in_your_own_folder%');
  perform tests.fails(
    format($q$ update public.profiles set photo_path = %L where id = tests.id('maya') $q$,
           tests.id('maya') || '/../' || tests.id('jordan') || '/1.jpg'),
    '%photo_is_in_your_own_folder%');

  -- The files themselves: only into your own folder of the avatars bucket.
  insert into storage.objects (bucket_id, name) values ('avatars', v_mine);
  perform tests.fails(
    format($q$ insert into storage.objects (bucket_id, name) values ('avatars', %L) $q$,
           tests.id('jordan') || '/1.jpg'),
    '%row-level security%');
  assert (select count(*) from storage.objects
          where bucket_id = 'avatars' and name = v_mine) = 1, 'you can list your own files';

  -- Everyone sees them on your profile; nobody else can change them.
  perform tests.act_as('jordan');
  assert (select photo_path from public.profiles where id = tests.id('maya')) = v_mine;
  assert (select socials ->> 'tiktok' from public.profiles where id = tests.id('maya')) = 'maya.r';
  update public.profiles set socials = '{"x": "hacked"}', photo_path = null
  where id = tests.id('maya');
  get diagnostics v_count = row_count;
  assert v_count = 0, 'you cannot change someone else''s photo or handles';
  assert (select count(*) from storage.objects
          where bucket_id = 'avatars' and name = v_mine) = 0,
    'another student cannot list (or delete) your files';

  -- And you can take both away again.
  perform tests.act_as('maya');
  update public.profiles set socials = '{}', photo_path = null where id = tests.id('maya');
  assert (public.get_my_profile()).socials = '{}'::jsonb;

  perform tests.act_as_owner();
  assert (select count(*) from pg_policies
          where schemaname = 'storage' and tablename = 'objects'
            and policyname like 'Students %photo%') = 3,
    'add, list and delete, each limited to your own folder';
  assert (select public and file_size_limit = 2097152 from storage.buckets
          where id = 'avatars'), 'photos are small and fetched by address';
end $$;

-- Signed-out visitors can do nothing.
do $$
begin
  perform set_config('request.jwt.claims', '', true);
  perform set_config('role', 'anon', true);
  perform tests.fails($q$ select * from public.outings $q$, '%permission denied%');
  perform tests.fails($q$ select * from public.profiles $q$, '%permission denied%');
  perform tests.fails($q$ select public.feed_outings() $q$, '%permission denied%');
  perform tests.fails($q$ select public.join_group('ABCDEF') $q$, '%permission denied%');
  perform set_config('role', 'none', true);
end $$;

-- ---------------------------------------------------------------------------
-- 3. Friends and groups
-- ---------------------------------------------------------------------------
do $$
declare
  v_group public.groups;
  v_code text;
begin
  -- Kaushik becomes friends with Jordan and Priya.
  perform tests.act_as('kaushik');
  assert public.send_friend_request(tests.id('jordan')) = 'requested';
  assert public.send_friend_request(tests.id('priya')) = 'requested';
  assert public.friend_status(tests.id('jordan')) = 'requested';
  perform tests.fails(
    $q$ select public.send_friend_request(tests.id('kaushik')) $q$, '%That''s you%');
  -- Only the person who was asked can accept.
  perform tests.fails(
    $q$ select public.respond_friend_request(tests.id('jordan'), true) $q$,
    '%no longer waiting%');

  perform tests.act_as('jordan');
  assert public.friend_status(tests.id('kaushik')) = 'incoming';
  perform public.respond_friend_request(tests.id('kaushik'), true);
  assert public.friend_status(tests.id('kaushik')) = 'friends';

  -- Asking someone who already asked you accepts their request.
  perform tests.act_as('priya');
  assert public.send_friend_request(tests.id('kaushik')) = 'friends';
  -- Priya and Jordan are friends too, so Kaushik and Priya have 1 mutual.
  perform public.send_friend_request(tests.id('jordan'));
  perform tests.act_as('jordan');
  perform public.respond_friend_request(tests.id('priya'), true);
  assert public.mutual_friend_count(tests.id('kaushik')) = 1,
    'Jordan and Kaushik share one friend (Priya)';

  -- You only see friendships you're part of.
  perform tests.act_as('maya');
  assert (select count(*) from public.friendships) = 0,
    'other people''s friendships are hidden';

  -- Kaushik creates a group and is its admin.
  perform tests.act_as('kaushik');
  v_group := public.create_group('Unit 2, Floor 4');
  insert into tests.made values ('unit2', v_group.id);
  assert v_group.invite_code ~ '^[A-Z0-9]{6}$', 'invite codes are 6 characters';
  assert (select role from public.group_members
          where group_id = v_group.id and user_id = tests.id('kaushik')) = 'admin';

  -- Non-members can't see the group or its code.
  perform tests.act_as('maya');
  assert (select count(*) from public.groups) = 0, 'groups are hidden from non-members';
  perform tests.fails($q$ select public.join_group('NOPE00') $q$, '%No group has that code%');

  -- Maya and Sam join with the code (any case).
  assert (public.join_group(lower(v_group.invite_code))).id = v_group.id;
  assert (select count(*) from public.group_members where group_id = v_group.id) = 2;
  perform tests.act_as('sam');
  perform public.join_group(v_group.invite_code);

  -- Only admins can reset the code or remove people.
  perform tests.fails(
    format($q$ select public.reset_invite_code(%L) $q$, v_group.id), '%Only admins%');
  perform tests.fails(
    format($q$ select public.remove_group_member(%L, %L) $q$, v_group.id, tests.id('maya')),
    '%Only admins%');

  perform tests.act_as('kaushik');
  v_code := public.reset_invite_code(v_group.id);
  assert v_code <> v_group.invite_code, 'reset gives a new code';
  perform tests.act_as('dev');
  perform tests.fails(
    format($q$ select public.join_group(%L) $q$, v_group.invite_code),
    '%No group has that code%');

  perform tests.act_as_owner();
end $$;

-- ---------------------------------------------------------------------------
-- 4. Visibility: private outings don't leak
-- ---------------------------------------------------------------------------
do $$
begin
  perform tests.act_as('kaushik');
  perform tests.post('public');
  perform tests.post('friends only', p_is_public => false, p_friends => true);
  perform tests.post('just jordan', p_is_public => false,
                     p_friend_ids => array[tests.id('jordan')]);
  perform tests.post('group only', p_is_public => false,
                     p_group_ids => array[tests.made('unit2')]);

  -- The audience has to be yours to choose.
  perform tests.fails(
    $q$ select tests.post('x1', p_is_public => false,
                          p_friend_ids => array[tests.id('maya')]) $q$,
    '%only pick people who are your friends%');
  perform tests.fails(
    $q$ select tests.post('x2', p_is_public => false) $q$, '%Choose who sees it%');
  perform tests.fails(
    $q$ select tests.post('x3', p_is_public => true,
                          p_group_ids => array[tests.made('unit2')]) $q$,
    '%can''t be combined%');
  perform tests.fails(
    $q$ select tests.post('x4', p_starts_in => '-1 minute') $q$, '%time in the future%');
  perform tests.fails(
    $q$ select tests.post('x5', p_size => 21) $q$, '%Group size is 2 to 20%');

  -- Jordan: a friend, not in the group.
  perform tests.act_as('jordan');
  assert tests.can_see('public');
  assert tests.can_see('friends only');
  assert tests.can_see('just jordan');
  assert not tests.can_see('group only'), 'group outings are hidden from non-members';

  -- Priya: a friend, but not the one who was picked.
  perform tests.act_as('priya');
  assert tests.can_see('friends only');
  assert not tests.can_see('just jordan'),
    'specific-friend outings are hidden from the host''s other friends';

  -- Maya: in the group, not a friend.
  perform tests.act_as('maya');
  assert tests.can_see('public');
  assert tests.can_see('group only');
  assert not tests.can_see('friends only'), 'friends-only outings are hidden from non-friends';
  assert not tests.can_see('just jordan');
  assert (select count(*) from public.outing_cards
          where id = tests.made('friends only')) = 0, 'the card view follows the same rule';
  assert (select count(*) from public.outing_members
          where outing_id = tests.made('friends only')) = 0, 'attendee lists follow it too';
  assert (select count(*) from public.outing_recipients) = 0,
    'who was picked is visible only to the host and that friend';
  perform tests.fails(
    format($q$ select public.join_outing(%L) $q$, tests.made('friends only')),
    '%isn''t shared with you%');
  perform tests.fails(
    format($q$ select public.join_outing(%L) $q$, gen_random_uuid()),
    '%isn''t shared with you%');

  -- Dev: no connection at all. Only the public outing.
  perform tests.act_as('dev');
  assert (select count(*) from public.outings
          where host_id = tests.id('kaushik')) = 1, 'a stranger sees only public outings';

  -- The feed splits the same outings into its two tabs.
  perform tests.act_as('jordan');
  assert (select count(*) from public.feed_outings('explore') f
          where (f ->> 'host_id')::uuid = tests.id('kaushik')) = 1;
  assert (select count(*) from public.feed_outings('friends_groups')) = 2;

  perform tests.act_as_owner();
end $$;

-- ---------------------------------------------------------------------------
-- 5. Joining: hard limits, leaving, approval
-- ---------------------------------------------------------------------------
do $$
declare
  v_card public.outing_cards;
  v_claim jsonb;
begin
  perform tests.act_as('kaushik');
  -- Shared with friends (Jordan) and the group (Maya), so joining is instant.
  -- An outing open to everyone would ask the host first: see below.
  perform tests.post('two seats', p_size => 2, p_hard_limit => true,
                     p_is_public => false, p_friends => true,
                     p_group_ids => array[tests.made('unit2')]);
  perform tests.post('ask first', p_requires_approval => true);
  perform tests.fails(
    format($q$ select public.leave_outing(%L) $q$, tests.made('two seats')),
    '%Hosts cancel instead of leaving%');

  select * into v_card from public.outing_cards where id = tests.made('two seats');
  assert v_card.going_count = 1 and v_card.spots_left = 1 and v_card.my_status = 'joined',
    'the host is the first person going';
  assert v_card.going_preview -> 0 ->> 'id' = tests.id('kaushik')::text;

  perform tests.act_as('jordan');
  assert public.join_outing(tests.made('two seats')) = 'joined';
  assert public.join_outing(tests.made('two seats')) = 'joined', 'joining twice is harmless';

  -- Full: Maya can't take a third seat.
  perform tests.act_as('maya');
  select * into v_card from public.outing_cards where id = tests.made('two seats');
  assert v_card.going_count = 2 and v_card.spots_left = 0 and v_card.my_status is null;
  perform tests.fails(
    format($q$ select public.join_outing(%L) $q$, tests.made('two seats')),
    '%This outing is full%');

  -- Jordan leaves, which frees the seat.
  perform tests.act_as('jordan');
  perform public.leave_outing(tests.made('two seats'));
  perform tests.act_as('maya');
  assert public.join_outing(tests.made('two seats')) = 'joined';
  assert (select friends_going from public.outing_cards
          where id = tests.made('two seats')) = 0;
  perform tests.act_as('priya');
  assert (select friends_going from public.outing_cards
          where id = tests.made('public')) = 1, 'Kaushik (the host) is Priya''s friend';

  -- The host can't shrink a hard limit below who is already going.
  perform tests.act_as('kaushik');
  perform public.update_outing(
    tests.made('public'), 'public (edited)', 'study', 'Moffitt Library',
    37.8726, -122.2607, now() + interval '5 hours', 6);
  assert (select what from public.outings where id = tests.made('public')) = 'public (edited)';
  perform tests.act_as('maya');
  perform tests.fails(
    format($q$ select public.update_outing(%L, 'mine now', 'food', 'x', 0, 0, now(), 4) $q$,
           tests.made('public')),
    '%Only the host can edit%');
  perform tests.fails(
    format($q$ select public.cancel_outing(%L) $q$, tests.made('public')),
    '%Only the host can cancel%');

  -- Open to everyone always asks the host first, whatever the app sent.
  -- With friends or groups it is the host's choice.
  assert (select requires_approval from public.outings
          where id = tests.made('public')),
    'a public outing needs approval even when posted and edited without it';
  assert not (select requires_approval from public.outings
              where id = tests.made('two seats')),
    'friends and groups: off unless the host asks for it';
  perform tests.act_as('kaushik');
  perform tests.post('opens up', p_is_public => false, p_friends => true);
  assert not (select requires_approval from public.outings
              where id = tests.made('opens up'));
  perform public.update_outing(
    tests.made('opens up'), 'opens up', 'food', 'Sproul Plaza',
    37.8696, -122.2590, now() + interval '3 hours', 4, p_is_public => true);
  assert (select requires_approval from public.outings
          where id = tests.made('opens up')), 'opening an outing to everyone turns it on';
  perform public.update_outing(
    tests.made('opens up'), 'opens up', 'food', 'Sproul Plaza',
    37.8696, -122.2590, now() + interval '3 hours', 4,
    p_is_public => false, p_share_with_friends => true);
  assert not (select requires_approval from public.outings
              where id = tests.made('opens up')), 'and back with friends it is a choice again';
  perform public.update_outing(
    tests.made('opens up'), 'opens up', 'food', 'Sproul Plaza',
    37.8696, -122.2590, now() + interval '3 hours', 4,
    p_is_public => false, p_share_with_friends => true, p_requires_approval => true);
  assert (select requires_approval from public.outings
          where id = tests.made('opens up')), 'which the host can still make';
  perform tests.act_as_owner();
  update public.outings set requires_approval = false
  where id = tests.made('ask first');
  assert (select requires_approval from public.outings
          where id = tests.made('ask first')), 'even a direct write can''t switch it off';
  perform tests.act_as('maya');

  -- Approval mode: a join is a request until the host accepts it.
  assert public.join_outing(tests.made('public')) = 'requested',
    'joining an outing open to everyone is a request';
  perform public.leave_outing(tests.made('public'));
  assert public.join_outing(tests.made('ask first')) = 'requested';
  assert (select going_count from public.outing_cards
          where id = tests.made('ask first')) = 1, 'a request isn''t going yet';
  perform tests.fails(
    format($q$ select public.respond_join_request(%L, %L, true) $q$,
           tests.made('ask first'), tests.id('maya')),
    '%Only the host can answer%');
  perform tests.act_as('kaushik');
  perform public.respond_join_request(tests.made('ask first'), tests.id('maya'), true);
  assert (select going_count from public.outing_cards
          where id = tests.made('ask first')) = 2;

  -- Notifications for requests. The host was told when Maya asked...
  assert (select count(*) from public.notifications
          where outing_id = tests.made('ask first') and kind = 'join_request'
            and actor_id = tests.id('maya')) = 1, 'the host is told someone asked';
  -- ...and the request she took back on the other outing needs no answer.
  assert (select read_at is not null and status = 'sent' from public.notifications
          where outing_id = tests.made('public') and kind = 'join_request'),
    'a withdrawn request stops waiting for the host';

  -- Maya is told she is in, and sees only her own notifications.
  perform tests.act_as('maya');
  assert (select count(*) from public.notifications
          where outing_id = tests.made('ask first') and kind = 'request_accepted'
            and actor_id = tests.id('kaushik') and read_at is null) = 1,
    'the person who asked is told the answer';
  assert (select count(*) from public.notifications where kind = 'join_request') = 0,
    'the host''s notifications are the host''s';

  -- Priya asks and is declined, twice. The host's row names whoever asked
  -- last; Priya's "declined" comes back as new the second time.
  perform tests.act_as('priya');
  assert public.join_outing(tests.made('ask first')) = 'requested';
  perform tests.act_as('kaushik');
  assert (select actor_id from public.notifications
          where outing_id = tests.made('ask first') and kind = 'join_request')
         = tests.id('priya'), 'one row per outing, naming the latest person';
  perform public.respond_join_request(tests.made('ask first'), tests.id('priya'), false);
  perform tests.act_as('priya');
  assert (select count(*) from public.notifications where kind = 'request_declined') = 1;
  update public.notifications set read_at = now() where kind = 'request_declined';
  perform public.join_outing(tests.made('ask first'));
  perform tests.act_as('kaushik');
  perform public.respond_join_request(tests.made('ask first'), tests.id('priya'), false);
  perform tests.act_as('priya');
  assert (select count(*) from public.notifications
          where kind = 'request_declined' and read_at is null) = 1,
    'a second answer is one notification, unread again';

  -- Phone notifications are handed to the server, once each, and to nobody
  -- else.
  perform tests.fails(
    format($q$ select public.claim_request_notifications(%L, %L) $q$,
           tests.made('ask first'), tests.id('kaushik')),
    '%permission denied%');
  perform tests.act_as_owner();
  v_claim := public.claim_request_notifications(
    tests.made('ask first'), tests.id('kaushik'));
  assert jsonb_array_length(v_claim) = 2, 'the host''s answers: Maya and Priya';
  assert v_claim::text like '%accepted your request%'
     and v_claim::text like '%declined your request%', v_claim::text;
  assert jsonb_array_length(public.claim_request_notifications(
    tests.made('ask first'), tests.id('kaushik'))) = 0, 'each is handed out once';
  v_claim := public.claim_request_notifications(
    tests.made('ask first'), tests.id('priya'));
  assert jsonb_array_length(v_claim) = 1
     and v_claim -> 0 ->> 'user_id' = tests.id('kaushik')::text
     and v_claim -> 0 ->> 'body' like '%asked to join%',
    'Priya''s request is the host''s phone notification';

  perform tests.act_as_owner();
end $$;

-- ---------------------------------------------------------------------------
-- 6. Repeating outings and cancelling
-- ---------------------------------------------------------------------------
do $$
declare
  v_first uuid;
  v_series uuid;
  v_second uuid;
begin
  perform tests.act_as('kaushik');
  v_first := tests.post('gym', p_repeat => array[1, 3, 5]::smallint[]);
  select series_id into v_series from public.outings where id = v_first;
  assert (select count(*) from public.outings where series_id = v_series) = 12,
    'Mon, Wed, Fri for 4 weeks is 12 outings';
  assert (select bool_and(extract(isodow from starts_at at time zone 'America/Los_Angeles')
                          in (1, 3, 5))
          from public.outings where series_id = v_series), 'only on the chosen days';
  assert (select min(starts_at) from public.outings where series_id = v_series)
         = (select starts_at from public.outings where id = v_first),
    'create_outing returns the first date';
  select id into v_second from public.outings
  where series_id = v_series order by starts_at offset 1 limit 1;

  -- Each date has its own attendee list.
  perform tests.act_as('jordan');
  perform public.join_outing(v_first);
  assert (select count(*) from public.outing_members
          where outing_id = v_second and user_id = tests.id('jordan')) = 0,
    'joining one date doesn''t join the rest';
  perform public.join_outing(v_second);

  -- Editing the whole series changes every date but keeps each date's day.
  perform tests.act_as('kaushik');
  perform public.update_outing(
    v_first, 'gym (early)', 'active', 'RSF', 37.8686, -122.2627,
    (select starts_at from public.outings where id = v_first), 6,
    p_whole_series => true);
  assert (select count(*) from public.outings
          where series_id = v_series and what = 'gym (early)') = 12;
  assert (select count(distinct (starts_at at time zone 'America/Los_Angeles')::date)
          from public.outings where series_id = v_series) = 12, 'dates are untouched';

  -- Cancel one date, then the whole series.
  perform public.cancel_outing(v_second);
  assert (select count(*) from public.outings
          where series_id = v_series and status = 'cancelled') = 1;
  perform public.cancel_outing(v_first, true);
  assert (select count(*) from public.outings
          where series_id = v_series and status = 'active') = 0,
    'cancelling the series cancels every upcoming date';

  -- Everyone who joined is told, in the app.
  perform tests.act_as('jordan');
  assert (select count(*) from public.notifications where kind = 'cancelled') = 2,
    'Jordan is told about both dates he joined';
  perform tests.fails(
    format($q$ select public.join_outing(%L) $q$, v_first), '%was cancelled%');
  assert (select count(*) from public.feed_outings() f
          where (f ->> 'series_id')::uuid = v_series) = 0, 'cancelled outings leave the feed';

  perform tests.act_as_owner();
end $$;

-- ---------------------------------------------------------------------------
-- 7. Feed filters and sort, in one query
-- ---------------------------------------------------------------------------
do $$
declare v_ids uuid[];
begin
  perform tests.act_as('dev');
  perform tests.post('near study', p_category => 'events', p_starts_in => '6 hours');
  perform tests.post('far trip', p_category => 'trips', p_starts_in => '1 hour',
                     p_lat => 37.3209, p_lng => -121.9480);

  -- Counted among Dev's outings only, so demo or real data doesn't interfere.
  perform tests.act_as('sam');
  assert (select count(*)
          from public.feed_outings(p_categories => array['trips']::public.outing_category[]) f
          where (f ->> 'host_id')::uuid = tests.id('dev')) = 1, 'category chip';
  assert (select count(*)
          from public.feed_outings(
            p_categories => array['trips', 'events']::public.outing_category[],
            p_to => now() + interval '2 hours') f
          where (f ->> 'host_id')::uuid = tests.id('dev')) = 1,
    'category and time chips combine';
  assert (select count(*) from public.feed_outings(p_friends_going => true)) = 0,
    'Sam has no friends going to anything';

  -- Soonest first by default; nearest first when asked.
  select array_agg((f ->> 'id')::uuid) into v_ids
  from public.feed_outings() f
  where (f ->> 'host_id')::uuid = tests.id('dev');
  assert v_ids = array[tests.made('far trip'), tests.made('near study')], 'soonest first';
  select array_agg((f ->> 'id')::uuid) into v_ids
  from public.feed_outings(p_sort => 'nearest', p_lat => 37.8696, p_lng => -122.2590) f
  where (f ->> 'host_id')::uuid = tests.id('dev');
  assert v_ids = array[tests.made('near study'), tests.made('far trip')], 'nearest first';
  assert (select (f ->> 'distance_miles')::numeric between 30 and 50
          from public.feed_outings(p_lat => 37.8696, p_lng => -122.2590) f
          where (f ->> 'id')::uuid = tests.made('far trip')), 'Berkeley to San Jose is about 40 miles';

  -- What has already started goes after everything still to come, whichever
  -- sort is on: here the near one started 10 minutes ago.
  perform tests.act_as_owner();
  update public.outings set starts_at = now() - interval '10 minutes'
  where id = tests.made('near study');
  perform tests.act_as('sam');
  select array_agg((f ->> 'id')::uuid) into v_ids
  from public.feed_outings() f
  where (f ->> 'host_id')::uuid = tests.id('dev');
  assert v_ids = array[tests.made('far trip'), tests.made('near study')],
    'started outings go last when soonest first';
  select array_agg((f ->> 'id')::uuid) into v_ids
  from public.feed_outings(p_sort => 'nearest', p_lat => 37.8696, p_lng => -122.2590) f
  where (f ->> 'host_id')::uuid = tests.id('dev');
  assert v_ids = array[tests.made('far trip'), tests.made('near study')],
    'started outings go last when nearest first too';

  -- Outings drop out of the feed 2 hours after they start.
  perform tests.act_as_owner();
  update public.outings set starts_at = now() - interval '119 minutes'
  where id = tests.made('far trip');
  perform tests.act_as('sam');
  assert (select count(*) from public.feed_outings() f
          where (f ->> 'id')::uuid = tests.made('far trip')) = 1, 'still listed just under 2 hours in';
  perform tests.act_as_owner();
  update public.outings set starts_at = now() - interval '121 minutes'
  where id = tests.made('far trip');
  perform tests.act_as('sam');
  assert (select count(*) from public.feed_outings() f
          where (f ->> 'id')::uuid = tests.made('far trip')) = 0, 'gone after 2 hours';
  perform tests.fails(
    format($q$ select public.join_outing(%L) $q$, tests.made('far trip')), '%is over%');

  -- The "Past" chip: what has left the feed, and only that.
  assert (select count(*) from public.feed_outings(p_past => true) f
          where (f ->> 'id')::uuid = tests.made('far trip')) = 1, 'it is under Past instead';
  assert (select count(*) from public.feed_outings(p_past => true) f
          where (f ->> 'id')::uuid = tests.made('near study')) = 0,
    'what is still listed is not past';
  -- By date, the most recent first, whatever sort is on.
  perform tests.act_as_owner();
  update public.outings set starts_at = now() - interval '1 day'
  where id = tests.made('near study');
  perform tests.act_as('sam');
  select array_agg((t.f ->> 'id')::uuid order by t.n) into v_ids
  from public.feed_outings(p_past => true, p_sort => 'nearest',
                           p_lat => 37.8696, p_lng => -122.2590)
       with ordinality as t (f, n)
  where (t.f ->> 'host_id')::uuid = tests.id('dev');
  assert v_ids = array[tests.made('far trip'), tests.made('near study')],
    'past outings are in date order, latest first';
  -- The tab and the category chips still narrow it.
  assert (select count(*)
          from public.feed_outings(
            p_past => true, p_categories => array['trips']::public.outing_category[]) f
          where (f ->> 'host_id')::uuid = tests.id('dev')) = 1;
  assert (select count(*) from public.feed_outings('friends_groups', p_past => true) f
          where (f ->> 'host_id')::uuid = tests.id('dev')) = 0;
  -- Back to a month ago and no further, and never a cancelled one.
  perform tests.act_as_owner();
  update public.outings set starts_at = now() - interval '31 days'
  where id = tests.made('near study');
  update public.outings set status = 'cancelled' where id = tests.made('far trip');
  perform tests.act_as('sam');
  assert (select count(*) from public.feed_outings(p_past => true) f
          where (f ->> 'host_id')::uuid = tests.id('dev')) = 0;

  perform tests.act_as_owner();
end $$;

-- ---------------------------------------------------------------------------
-- 7b. An optional end: an end time, a range of dates, both or neither
-- ---------------------------------------------------------------------------
do $$
declare
  v_id uuid;
  v_trip uuid;
  v_series uuid;
  v_start timestamptz;
begin
  perform tests.act_as('dev');

  -- Neither: nothing changes for an outing posted the old way.
  assert (select ends_at is null and has_end_time from public.outings
          where id = tests.made('near study'));

  -- An end time the same evening.
  v_id := public.create_outing(
    p_what => 'two hours', p_category => 'study', p_place_name => 'Moffitt',
    p_lat => 37.8726, p_lng => -122.2607,
    p_starts_at => now() + interval '1 hour', p_expected_size => 4,
    p_ends_at => now() + interval '3 hours');
  insert into tests.made values ('two hours', v_id);
  assert (select has_end_time and ends_at - starts_at = interval '2 hours'
          from public.outings where id = v_id);

  -- A range of dates with no end time.
  v_trip := public.create_outing(
    p_what => 'weekend trip', p_category => 'trips', p_place_name => 'Tahoe',
    p_lat => 39.0968, p_lng => -120.0324,
    p_starts_at => now() + interval '1 hour', p_expected_size => 4,
    p_ends_at => now() + interval '2 days', p_has_end_time => false);
  insert into tests.made values ('weekend trip', v_trip);
  assert not (select has_end_time from public.outings where id = v_trip);

  -- The end has to make sense.
  perform tests.fails(
    $q$ select public.create_outing(
          p_what => 'x', p_category => 'food', p_place_name => 'y', p_lat => 0,
          p_lng => 0, p_starts_at => now() + interval '2 hours',
          p_expected_size => 4, p_ends_at => now() + interval '1 hour') $q$,
    '%end has to be after the start%');
  perform tests.fails(
    $q$ select public.create_outing(
          p_what => 'x', p_category => 'food', p_place_name => 'y', p_lat => 0,
          p_lng => 0, p_starts_at => now() + interval '2 hours',
          p_expected_size => 4, p_ends_at => now() + interval '40 days') $q$,
    '%up to a month%');
  perform tests.fails(
    $q$ select public.create_outing(
          p_what => 'x', p_category => 'food', p_place_name => 'y', p_lat => 0,
          p_lng => 0, p_starts_at => now() + interval '2 hours',
          p_expected_size => 4, p_repeat_days => array[1, 3]::smallint[],
          p_ends_at => now() + interval '3 days') $q$,
    '%repeating outing is one day%');
  perform tests.act_as_owner();
  perform tests.fails(
    format($q$ update public.outings set ends_at = starts_at - interval '1 minute'
               where id = %L $q$, v_id),
    '%ends_after_it_starts%');
  perform tests.act_as('dev');

  -- Every date of a repeating outing is as long as the first.
  v_id := public.create_outing(
    p_what => 'daily hour', p_category => 'active', p_place_name => 'RSF',
    p_lat => 37.8686, p_lng => -122.2627,
    p_starts_at => now() + interval '1 hour', p_expected_size => 4,
    p_repeat_days => array[1, 2, 3, 4, 5, 6, 7]::smallint[],
    p_ends_at => now() + interval '2 hours');
  select series_id, starts_at into v_series, v_start
  from public.outings where id = v_id;
  assert (select count(*) from public.outings where series_id = v_series) = 28;
  -- (To the hour: on the two nights a year the clocks change, a date's
  -- length is an hour off for anything that runs through 2 AM.)
  assert (select count(*) from public.outings
          where series_id = v_series
            and ends_at - starts_at not between interval '0' and interval '2 hours') = 0;
  assert (select count(*) from public.outings
          where series_id = v_series and ends_at - starts_at = interval '1 hour') >= 26;

  -- Editing the whole series gives every date the new length; leaving the
  -- end out takes it away again.
  perform public.update_outing(
    v_id, 'daily hour', 'active', 'RSF', 37.8686, -122.2627, v_start, 4,
    p_whole_series => true, p_ends_at => v_start + interval '90 minutes');
  assert (select count(*) from public.outings
          where series_id = v_series
            and ends_at - starts_at = interval '90 minutes') >= 26;
  perform public.update_outing(
    v_id, 'daily hour', 'active', 'RSF', 37.8686, -122.2627, v_start, 4,
    p_whole_series => true);
  assert (select count(*) from public.outings
          where series_id = v_series and ends_at is not null) = 0;

  -- A trip is listed, and can be joined, until it ends.
  perform tests.act_as_owner();
  update public.outings
  set starts_at = now() - interval '5 hours', ends_at = now() + interval '1 day'
  where id = v_trip;
  perform tests.act_as('sam');
  assert (select count(*) from public.feed_outings() f
          where (f ->> 'id')::uuid = v_trip) = 1, 'a trip stays listed until it ends';
  assert (select (f ->> 'ends_at') is not null and (f ->> 'has_end_time') = 'false'
          from public.feed_outings() f where (f ->> 'id')::uuid = v_trip),
    'the card says when it ends';
  -- The time chips match by overlap: it began before the window and is
  -- still going on in it.
  assert (select count(*)
          from public.feed_outings(p_from => now() + interval '2 hours',
                                   p_to => now() + interval '6 hours') f
          where (f ->> 'id')::uuid = v_trip) = 1, 'chips match what is still on';
  assert (select count(*)
          from public.feed_outings(p_from => now() + interval '2 days') f
          where (f ->> 'id')::uuid = v_trip) = 0;
  perform public.join_outing(v_trip);

  perform tests.act_as_owner();
  update public.outings
  set starts_at = now() - interval '3 days', ends_at = now() - interval '1 minute'
  where id = v_trip;
  perform tests.act_as('maya');
  assert (select count(*) from public.feed_outings() f
          where (f ->> 'id')::uuid = v_trip) = 0, 'gone once it has ended';
  perform tests.fails(
    format($q$ select public.join_outing(%L) $q$, v_trip), '%is over%');

  -- A short one that has ended is still listed until 2 hours after its
  -- start, like an outing with no end.
  perform tests.act_as_owner();
  update public.outings
  set starts_at = now() - interval '90 minutes', ends_at = now() - interval '30 minutes'
  where id = tests.made('two hours');
  perform tests.act_as('maya');
  assert (select count(*) from public.feed_outings() f
          where (f ->> 'id')::uuid = tests.made('two hours')) = 1;

  perform tests.act_as_owner();
end $$;

-- ---------------------------------------------------------------------------
-- 8. Leaving a group, removing members, blocking
-- ---------------------------------------------------------------------------
do $$
begin
  -- Maya joins a group outing, then leaves the group: she keeps that outing
  -- but doesn't see new ones.
  perform tests.act_as('maya');
  perform public.join_outing(tests.made('group only'));
  perform public.remove_group_member(tests.made('unit2'), tests.id('maya'));
  assert tests.can_see('group only'), 'you keep outings you already joined';
  perform tests.act_as('kaushik');
  perform tests.post('group only 2', p_is_public => false,
                     p_group_ids => array[tests.made('unit2')]);
  perform tests.act_as('maya');
  assert not tests.can_see('group only 2'), 'but not the group''s new outings';

  -- An admin removes Sam.
  perform tests.act_as('kaushik');
  perform public.remove_group_member(tests.made('unit2'), tests.id('sam'));
  perform tests.act_as('sam');
  assert not tests.can_see('group only');
  assert (select count(*) from public.groups) = 0;

  -- When the last member leaves, the group is deleted.
  perform tests.act_as('kaushik');
  perform public.remove_group_member(tests.made('unit2'), tests.id('kaushik'));
  perform tests.act_as_owner();
  assert not exists (select 1 from public.groups where id = tests.made('unit2'));

  -- Blocking hides each person's outings from the other and ends the friendship.
  perform tests.act_as('jordan');
  assert tests.can_see('friends only');
  perform public.block_user(tests.id('kaushik'));
  assert public.friend_status(tests.id('kaushik')) = 'none', 'blocking removes the friendship';
  assert not tests.can_see('public'), 'you don''t see outings from someone you blocked';
  assert not tests.can_see('friends only');
  perform tests.post('jordan public');
  perform tests.act_as('kaushik');
  assert not tests.can_see('jordan public'), 'and they don''t see yours';
  perform tests.fails(
    $q$ select public.send_friend_request(tests.id('jordan')) $q$, '%can''t send this request%');
  assert (select count(*) from public.blocks) = 0, 'you can''t see who blocked you';

  perform tests.act_as('jordan');
  perform public.unblock_user(tests.id('kaushik'));
  assert tests.can_see('public');

  -- Reports go in; nobody can read them back.
  insert into public.reports (outing_id, reason) values (tests.made('public'), 'Spam');
  perform tests.fails($q$ select * from public.reports $q$, '%permission denied%');
  perform tests.fails(
    $q$ insert into public.reports (reporter_id, user_id, reason)
        values (tests.id('maya'), tests.id('dev'), 'framing someone') $q$,
    '%permission denied%');

  perform tests.act_as_owner();
end $$;

-- ---------------------------------------------------------------------------
-- 9. Friend-request limit
-- ---------------------------------------------------------------------------
do $$
begin
  perform tests.sign_up('crowd' || n) from generate_series(1, 21) as n;
  perform tests.act_as('dev');
  perform public.send_friend_request(tests.id('crowd' || n)) from generate_series(1, 20) as n;
  perform tests.fails(
    $q$ select public.send_friend_request(tests.id('crowd21')) $q$, '%20 pending requests%');
  -- Cancelling one makes room.
  perform public.respond_friend_request(tests.id('crowd1'), false);
  assert public.send_friend_request(tests.id('crowd21')) = 'requested';
  perform tests.act_as_owner();
end $$;

-- ---------------------------------------------------------------------------
-- 10. Alerts: who is told, once each, and the limits
-- ---------------------------------------------------------------------------
do $$
declare
  v_group public.groups;
  v_result jsonb;
  v_outing uuid;
  v_quiet boolean := extract(hour from now() at time zone 'America/Los_Angeles') >= 22
                  or extract(hour from now() at time zone 'America/Los_Angeles') < 8;
  v_claim jsonb;
  v_marked integer;
begin
  -- Priya chose texts and has a confirmed number (what verify-phone writes).
  update public.users
  set phone = '+15105550101', phone_verified_at = now(), sms_opt_in_at = now(),
      notify_channel = 'text'
  where id = tests.id('priya');

  -- Kaushik: friends with Priya; a new group with Priya and Maya in it.
  perform tests.act_as('kaushik');
  v_group := public.create_group('Alerts test');
  perform tests.act_as('priya');
  perform public.join_group(v_group.invite_code);
  perform tests.act_as('maya');
  perform public.join_group(v_group.invite_code);

  perform tests.act_as('kaushik');
  v_outing := tests.post('boba', p_is_public => false, p_friends => true,
                         p_group_ids => array[v_group.id]);

  -- Students can't call the queue themselves.
  perform tests.fails(
    format($q$ select public.queue_outing_notifications(%L, %L) $q$,
           v_outing, tests.id('kaushik')),
    '%permission denied%');

  perform tests.act_as_service();
  perform tests.fails(
    format($q$ select public.queue_outing_notifications(%L, %L) $q$,
           v_outing, tests.id('maya')),
    '%Only the host can send alerts%');

  v_result := public.queue_outing_notifications(v_outing, tests.id('kaushik'));
  assert jsonb_array_length(v_result -> 'recipients') = 2,
    'Priya (friend and group member) and Maya are told once each, the host never';
  assert v_result ->> 'message' like 'Kaushik invited you: boba, % at Sproul Plaza. Open TagAlong to join. Reply STOP to opt out.',
    'the invite text reads as the PRD says: ' || (v_result ->> 'message');
  assert (select channel from public.notifications
          where outing_id = v_outing and user_id = tests.id('maya')) = 'app';
  assert (select channel from public.notifications
          where outing_id = v_outing and user_id = tests.id('priya'))
         = (case when v_quiet then 'app' else 'text' end)::public.notify_channel,
    'texts become app notifications during quiet hours';

  -- Asking again never double-sends.
  perform public.queue_outing_notifications(v_outing, tests.id('kaushik'));
  assert (select count(*) from public.notifications
          where outing_id = v_outing and kind = 'invite') = 2;

  -- Public outings alert no one.
  assert public.queue_outing_notifications(tests.made('public'), tests.id('kaushik'))
         ->> 'skipped' = 'public';

  -- Free mode: the host's phone gets the numbers still waiting on a text, once.
  perform tests.act_as('maya');
  perform tests.fails(
    format($q$ select public.claim_device_sms_targets(%L) $q$, v_outing),
    '%Only the host can send alerts%');
  assert (select count(*) from public.notifications) >= 1, 'Maya sees her own alerts';
  assert (select count(*) from public.notifications
          where user_id <> tests.id('maya')) = 0, 'and nobody else''s';

  -- The inbox: she can mark her own read, and change nothing else.
  update public.notifications set read_at = now() where read_at is null;
  get diagnostics v_marked = row_count;
  -- Hers are this invitation and "accepted" from the approval test above.
  assert v_marked = 2, 'marking read touches only her own notifications';
  perform tests.fails(
    $q$ update public.notifications set status = 'failed' $q$, '%permission denied%');
  perform tests.fails(
    $q$ update public.notifications set user_id = tests.id('maya') $q$, '%permission denied%');
  perform tests.fails(
    $q$ delete from public.notifications $q$, '%permission denied%');
  perform tests.fails(
    $q$ insert into public.notifications (outing_id, user_id) values (gen_random_uuid(), tests.id('maya')) $q$,
    '%permission denied%');
  perform tests.act_as('kaushik');
  v_claim := public.claim_device_sms_targets(v_outing);
  assert v_claim -> 'phones' = (case when v_quiet then '[]' else '["+15105550101"]' end)::jsonb,
    'the host gets the text-preference numbers: ' || v_claim::text;
  assert public.claim_device_sms_targets(v_outing) -> 'phones' = '[]'::jsonb,
    'and only once';

  -- A repeating outing alerts only for its first date.
  v_outing := tests.post('weekly', p_is_public => false, p_friends => true,
                         p_repeat => array[2, 4]::smallint[]);
  perform tests.act_as_service();
  assert jsonb_array_length(
    public.queue_outing_notifications(v_outing, tests.id('kaushik')) -> 'recipients') = 1;
  assert public.queue_outing_notifications(
           (select o.id from public.outings o
            where o.series_id = (select series_id from public.outings where id = v_outing)
            order by o.starts_at offset 1 limit 1),
           tests.id('kaushik')) ->> 'skipped' = 'series';

  -- Five notified outings per host per day. "boba" and "weekly" were two.
  for n in 3 .. 5 loop
    perform tests.act_as('kaushik');
    v_outing := tests.post('alert ' || n, p_is_public => false, p_friends => true);
    perform tests.act_as_service();
    assert public.queue_outing_notifications(v_outing, tests.id('kaushik')) ->> 'skipped' is null;
  end loop;
  perform tests.act_as('kaushik');
  v_outing := tests.post('alert 6', p_is_public => false, p_friends => true);
  perform tests.act_as_service();
  assert public.queue_outing_notifications(v_outing, tests.id('kaushik'))
         ->> 'skipped' = 'daily_limit', 'the sixth outing of the day posts without alerts';

  perform tests.act_as_owner();
end $$;

-- ---------------------------------------------------------------------------
-- 11. The Friends page: requests waiting, friends' outings, people to add
-- ---------------------------------------------------------------------------
do $$
declare
  v_ids uuid[];
  v_row record;
  v_floor public.groups;
  v_chess public.groups;
begin
  perform tests.act_as_owner();
  perform tests.sign_up(n)
  from unnest(array['ana', 'bo', 'cy', 'di', 'ed', 'fay']) as n;

  -- Ana, Bo and Cy are all friends with each other.
  perform tests.act_as('ana');
  perform public.send_friend_request(tests.id('bo'));
  perform public.send_friend_request(tests.id('cy'));
  perform tests.act_as('bo');
  perform public.respond_friend_request(tests.id('ana'), true);
  perform public.send_friend_request(tests.id('cy'));
  perform tests.act_as('cy');
  perform public.respond_friend_request(tests.id('ana'), true);
  perform public.respond_friend_request(tests.id('bo'), true);

  -- Requests waiting: the page lists the ones sent to you and the ones you
  -- sent. Declining takes it off both lists.
  perform tests.act_as('di');
  perform public.send_friend_request(tests.id('ana'));
  assert (select array_agg(addressee_id) from public.friendships
          where requester_id = tests.id('di') and status = 'pending')
         = array[tests.id('ana')], 'Di sees it as sent';
  perform tests.act_as('ana');
  assert (select array_agg(requester_id) from public.friendships
          where addressee_id = tests.id('ana') and status = 'pending')
         = array[tests.id('di')], 'Ana sees it as waiting for her';
  perform public.respond_friend_request(tests.id('di'), false);
  assert (select count(*) from public.friendships where status = 'pending') = 0;
  perform tests.act_as('di');
  assert (select count(*) from public.friendships) = 0, 'gone for Di too';

  -- ---- friends_outings() ---------------------------------------------------
  perform tests.act_as('ana');
  assert (select count(*) from public.friends_outings()) = 0, 'no plans yet';

  perform tests.act_as('bo');
  perform tests.post('bo hike', p_starts_in => '5 hours');
  perform tests.post('bo dinner', p_is_public => false, p_friends => true,
                     p_starts_in => '2 hours');
  perform tests.post('bo tiny', p_is_public => false, p_friends => true,
                     p_size => 2, p_hard_limit => true, p_starts_in => '3 hours');
  perform tests.post('bo already on', p_is_public => false, p_friends => true,
                     p_starts_in => '1 hour');
  perform tests.act_as('di');
  perform tests.post('di lunch', p_starts_in => '1 hour');
  -- Cy joins Bo's dinner, and the tiny one, which is then full.
  perform tests.act_as('cy');
  perform public.join_outing(tests.made('bo dinner'));
  perform public.join_outing(tests.made('bo tiny'));
  perform tests.act_as_owner();
  update public.outings set starts_at = now() - interval '1 minute'
  where id = tests.made('bo already on');

  perform tests.act_as('ana');
  select array_agg(f.outing_id order by f.n) into v_ids
  from public.friends_outings() with ordinality
       as f (outing_id, friend_ids, going_count, n);
  assert v_ids = array[tests.made('bo dinner'), tests.made('bo hike')],
    'soonest first; not a stranger''s, not a full one, not one that has started';
  select * into v_row from public.friends_outings() f
  where f.outing_id = tests.made('bo dinner');
  assert v_row.friend_ids = array[tests.id('bo'), tests.id('cy')],
    'which friends are going, the host first';
  assert v_row.going_count = 2;
  assert (select count(*) from public.friends_outings(1)) = 1, 'at most as many as asked';

  -- Ed is Cy's friend but not Bo's, so he can't see Bo's friends-only
  -- outings, and they are never offered to him.
  perform tests.act_as('ed');
  perform public.send_friend_request(tests.id('cy'));
  perform tests.act_as('cy');
  perform public.respond_friend_request(tests.id('ed'), true);
  perform tests.act_as('ed');
  assert (select count(*) from public.friends_outings()) = 0,
    'an outing you can''t see is never listed';

  -- Once Ana has asked to join, or is going, it leaves her list.
  perform tests.act_as('ana');
  assert public.join_outing(tests.made('bo hike')) = 'requested';
  assert public.join_outing(tests.made('bo dinner')) = 'joined';
  assert (select count(*) from public.friends_outings()) = 0;

  -- ---- people_you_may_know() -----------------------------------------------
  -- Ana is going to Bo's dinner with Bo and Cy. Both are friends already.
  assert (select count(*) from public.people_you_may_know()) = 0,
    'friends are never suggested';

  v_floor := public.create_group('Floor 4');
  v_chess := public.create_group('Chess club');
  perform tests.post('ana picnic', p_starts_in => '4 hours');
  perform tests.act_as('di');
  perform public.join_group(v_floor.invite_code);
  perform public.join_group(v_chess.invite_code);
  perform tests.act_as('ed');
  perform public.join_group(v_floor.invite_code);
  perform tests.act_as('bo');
  perform public.join_group(v_floor.invite_code);
  -- Fay shares no group with Ana, but is going to her picnic.
  perform tests.act_as('fay');
  perform public.join_outing(tests.made('ana picnic'));
  perform tests.act_as('ana');
  perform public.respond_join_request(tests.made('ana picnic'), tests.id('fay'), true);

  select array_agg(p.user_id order by p.n) into v_ids
  from public.people_you_may_know() with ordinality
       as p (user_id, shared_groups, group_name, outing_what, n);
  assert v_ids = array[tests.id('di'), tests.id('ed'), tests.id('fay')],
    'most groups in common first, then a shared outing; never Bo, a friend';
  select * into v_row from public.people_you_may_know() p
  where p.user_id = tests.id('di');
  assert v_row.shared_groups = 2 and v_row.outing_what is null;
  select * into v_row from public.people_you_may_know() p
  where p.user_id = tests.id('ed');
  assert v_row.shared_groups = 1 and v_row.group_name = 'Floor 4';
  select * into v_row from public.people_you_may_know() p
  where p.user_id = tests.id('fay');
  assert v_row.shared_groups = 0 and v_row.outing_what = 'ana picnic';
  assert (select count(*) from public.people_you_may_know(2)) = 2;

  -- A request waiting in either direction takes someone off the list, and
  -- so does a block, on both sides.
  perform public.send_friend_request(tests.id('di'));
  perform tests.act_as('ed');
  perform public.send_friend_request(tests.id('ana'));
  perform tests.act_as('ana');
  perform public.block_user(tests.id('fay'));
  assert (select count(*) from public.people_you_may_know()) = 0;
  perform tests.act_as('fay');
  assert (select count(*) from public.people_you_may_know() p
          where p.user_id = tests.id('ana')) = 0, 'nor is Ana suggested to Fay';

  -- Signed-out visitors can call neither.
  perform set_config('request.jwt.claims', '', true);
  perform set_config('role', 'anon', true);
  perform tests.fails(
    $q$ select * from public.friends_outings() $q$, '%permission denied%');
  perform tests.fails(
    $q$ select * from public.people_you_may_know() $q$, '%permission denied%');

  perform tests.act_as_owner();
end $$;

rollback;
