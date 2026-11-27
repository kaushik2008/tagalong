-- TagAlong · the feed puts what has already started at the end
--
-- An outing stays in the feed for 2 hours after it starts, so latecomers can
-- still find it. Until now those sat at the top of "Soonest first", above
-- everything you could still plan for. Now:
--
--   1. outings still to come, soonest first (or nearest first)
--   2. outings that have already started, the latest start first
--
-- The time chips changed with it: "Now" and "Tonight" became one "Today"
-- chip, which the app sends as p_from = null, p_to = midnight tonight.
-- Nothing else about the function changes (same filters, same columns).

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
    and c.starts_at > now() - interval '2 hours'
    and c.is_public = (p_tab = 'explore')
    and (p_from is null or c.starts_at >= p_from)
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
