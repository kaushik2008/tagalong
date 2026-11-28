-- TagAlong · the "Past" chip
--
-- The feed could only show outings that are still listed. The "Past" time
-- chip shows the ones that have left it: over, and no longer joinable.
--
-- feed_outings() gets one more argument, p_past. With it:
--   * what is returned is every active outing whose listing has ended
--     (2 hours after it started, or when it ended if that is later), back
--     to 30 days ago, which is as far back as the app keeps outings;
--   * the order is by date, the most recent first, whatever p_sort says;
--   * the tab, category and "friends going" filters work as before.
-- Without it nothing changes.
--
-- (Dropped first: a second function with the same name would make calls
-- that leave p_past out ambiguous.)

drop function public.feed_outings(
  text, timestamptz, timestamptz, public.outing_category[], boolean, text,
  double precision, double precision);

create function public.feed_outings(
  p_tab text default 'explore',
  p_from timestamptz default null,
  p_to timestamptz default null,
  p_categories public.outing_category[] default null,
  p_friends_going boolean default false,
  p_sort text default 'soonest',
  p_lat double precision default null,
  p_lng double precision default null,
  p_past boolean default false)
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
    and case when coalesce(p_past, false)
          then private.listed_until(c.starts_at, c.ends_at) <= now()
               and c.starts_at > now() - interval '30 days'
          else private.listed_until(c.starts_at, c.ends_at) > now()
        end
    and c.is_public = (p_tab = 'explore')
    and (p_from is null or coalesce(c.ends_at, c.starts_at) >= p_from)
    and (p_to is null or c.starts_at < p_to)
    and (p_categories is null
         or cardinality(p_categories) = 0
         or c.category = any (p_categories))
    and (not p_friends_going or c.friends_going > 0)
  order by
    -- Past: by date, the most recent first.
    case when coalesce(p_past, false) then c.starts_at end desc nulls last,
    (c.starts_at <= now()),                              -- still to come first
    case when p_sort = 'nearest' then d.miles end nulls last,
    case when c.starts_at > now() then c.starts_at end,  -- to come: soonest first
    c.starts_at desc                                     -- started: latest first
  -- A month of a whole campus could be long. The current feed has no limit.
  limit case when coalesce(p_past, false) then 200 end;
$$;

-- ---- Who may call what ------------------------------------------------------
-- The re-created function starts out callable by everyone, so repeat the
-- rule from the earlier migrations.

revoke execute on all functions in schema public from public, anon, authenticated;
grant execute on all functions in schema public to authenticated, service_role;

revoke execute on function public.queue_outing_notifications(uuid, uuid) from authenticated;
revoke execute on function public.claim_request_notifications(uuid, uuid) from authenticated;
revoke execute on function public.handle_new_user() from authenticated;
