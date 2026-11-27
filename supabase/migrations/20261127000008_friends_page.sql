-- TagAlong · the two lists on the Friends page
--
--   friends_outings()        "Your friends are going to…"
--   people_you_may_know()    suggestions of students to add
--
-- Both run as the caller, so the rules already in place decide what they can
-- return: an outing the student can't see, or the members of a group they
-- aren't in, never show up here.

-- ---- Your friends are going to… -----------------------------------------------
-- Outings that haven't started, that at least one friend is going to, and
-- that the caller isn't going to (and hasn't asked to join), soonest first.
-- A full outing is left out: there is nothing to tap.
--
--   friend_ids     the friends who are going: the host first if they are
--                  one, then in the order they joined
--   going_count    everyone who is going

create function public.friends_outings(p_limit integer default 3)
returns table (outing_id uuid, friend_ids uuid[], going_count integer)
language sql stable
set search_path = ''
as $$
  select o.id, g.friend_ids, g.going_count
  from public.outings o
  cross join lateral (
    select
      array_agg(om.user_id
                order by (om.user_id = o.host_id) desc, om.joined_at, om.user_id)
        filter (where private.are_friends(om.user_id, (select auth.uid())))
        as friend_ids,
      count(*)::integer as going_count
    from public.outing_members om
    where om.outing_id = o.id and om.status = 'joined'
  ) g
  where o.status = 'active'
    and o.starts_at >= now()
    and g.friend_ids is not null
    and not (o.hard_limit and g.going_count >= o.expected_size)
    and not exists (
      select 1 from public.outing_members mine
      where mine.outing_id = o.id
        and mine.user_id = (select auth.uid())
        and mine.status in ('joined', 'requested'))
  order by o.starts_at, o.id
  limit greatest(1, least(coalesce(p_limit, 3), 20));
$$;

-- ---- People you may know --------------------------------------------------------
-- Students the caller isn't friends with and has no request waiting with in
-- either direction, ranked by what they share:
--
--   1. groups in common, most first   ("In Unit 2, Floor 4", "In 2 of your groups")
--   2. going to the same upcoming outing   ("Also going to Boba run")
--
-- Profiles don't record where someone lives, so "on your floor" is a shared
-- group like any other (floors are groups people make).
--
--   shared_groups   how many groups you are both in
--   group_name      one of them (the app names it when there is exactly one)
--   outing_what     an upcoming outing you are both going to, if any

create function public.people_you_may_know(p_limit integer default 3)
returns table (
  user_id uuid,
  shared_groups integer,
  group_name text,
  outing_what text)
language sql stable
set search_path = ''
as $$
  with in_my_groups as (
    select other.user_id,
           count(*)::integer as shared_groups,
           min(g.name) as group_name
    from public.group_members mine
    join public.group_members other
      on other.group_id = mine.group_id and other.user_id <> mine.user_id
    join public.groups g on g.id = mine.group_id
    where mine.user_id = (select auth.uid())
    group by other.user_id
  ),
  going_with_me as (
    select distinct on (other.user_id) other.user_id, o.what
    from public.outing_members mine
    join public.outings o
      on o.id = mine.outing_id and o.status = 'active' and o.starts_at >= now()
    join public.outing_members other
      on other.outing_id = o.id
     and other.status = 'joined'
     and other.user_id <> mine.user_id
    where mine.user_id = (select auth.uid()) and mine.status = 'joined'
    order by other.user_id, o.starts_at
  ),
  candidates as (
    select coalesce(g.user_id, w.user_id) as user_id,
           coalesce(g.shared_groups, 0) as shared_groups,
           g.group_name,
           w.what as outing_what
    from in_my_groups g
    full join going_with_me w on w.user_id = g.user_id
  )
  select c.user_id, c.shared_groups, c.group_name, c.outing_what
  from candidates c
  join public.profiles p on p.id = c.user_id
  where not private.is_blocked_between(c.user_id, (select auth.uid()))
    -- Not a friend already, and no request waiting either way.
    and not exists (
      select 1 from public.friendships f
      where (f.requester_id = c.user_id and f.addressee_id = (select auth.uid()))
         or (f.addressee_id = c.user_id and f.requester_id = (select auth.uid())))
  order by c.shared_groups desc, (c.outing_what is not null) desc, p.name, c.user_id
  limit greatest(1, least(coalesce(p_limit, 3), 20));
$$;

-- ---- Who may call what ------------------------------------------------------
-- New functions start out callable by everyone, so repeat the rule from the
-- earlier migrations: signed-in students may call the app's functions,
-- signed-out visitors nothing, and the server-only ones stay server-only.

revoke execute on all functions in schema public from public, anon, authenticated;
grant execute on all functions in schema public to authenticated, service_role;

revoke execute on function public.queue_outing_notifications(uuid, uuid) from authenticated;
revoke execute on function public.claim_request_notifications(uuid, uuid) from authenticated;
revoke execute on function public.handle_new_user() from authenticated;
