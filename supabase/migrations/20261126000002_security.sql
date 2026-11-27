-- TagAlong security: who can read what.
--
-- The app only ever reads tables directly. Every write that has a rule
-- (posting, joining, groups, friends, alerts) goes through a function in the
-- next migration, so there are almost no insert/update/delete policies here.
--
-- The one rule that matters most is private.can_see_outing(): an outing is
-- returned only if it is public, you host it, you already joined it, you are
-- in one of its groups, you are one of its specific friends, or it is shared
-- with all friends and the host is your friend. Realtime uses the same
-- policies, so live updates can't leak a private outing either.

-- ---- Helpers --------------------------------------------------------------
-- These live in a schema the API does not expose, so the app can't call them
-- to probe who is friends with whom. They are "security definer" so that a
-- policy can look at other tables without tripping over those tables' own
-- policies.

create schema if not exists private;
grant usage on schema private to authenticated, service_role;

-- The signed-in student's id, or an error for a signed-out caller.
create function private.current_user_id()
returns uuid
language plpgsql stable
set search_path = ''
as $$
declare
  v_uid uuid := auth.uid();
begin
  if v_uid is null then
    raise exception 'Sign in first.' using errcode = '42501';
  end if;
  return v_uid;
end;
$$;

create function private.are_friends(a uuid, b uuid)
returns boolean
language sql stable security definer
set search_path = ''
as $$
  select exists (
    select 1 from public.friendships f
    where f.status = 'accepted'
      and ((f.requester_id = a and f.addressee_id = b)
        or (f.requester_id = b and f.addressee_id = a))
  );
$$;

create function private.is_group_member(p_group_id uuid, p_user_id uuid)
returns boolean
language sql stable security definer
set search_path = ''
as $$
  select exists (
    select 1 from public.group_members gm
    where gm.group_id = p_group_id and gm.user_id = p_user_id
  );
$$;

create function private.is_group_admin(p_group_id uuid, p_user_id uuid)
returns boolean
language sql stable security definer
set search_path = ''
as $$
  select exists (
    select 1 from public.group_members gm
    where gm.group_id = p_group_id and gm.user_id = p_user_id and gm.role = 'admin'
  );
$$;

-- True if either student has blocked the other.
create function private.is_blocked_between(a uuid, b uuid)
returns boolean
language sql stable security definer
set search_path = ''
as $$
  select exists (
    select 1 from public.blocks bl
    where (bl.blocker_id = a and bl.blocked_id = b)
       or (bl.blocker_id = b and bl.blocked_id = a)
  );
$$;

-- The visibility rule.
create function private.can_see_outing(p_outing public.outings, p_user_id uuid)
returns boolean
language sql stable security definer
set search_path = ''
as $$
  select p_user_id is not null and (
    p_outing.host_id = p_user_id
    or (
      not private.is_blocked_between(p_outing.host_id, p_user_id)
      and (
        p_outing.is_public
        or (p_outing.share_with_friends
            and private.are_friends(p_outing.host_id, p_user_id))
        or exists (
          select 1 from public.outing_recipients r
          where r.outing_id = p_outing.id and r.user_id = p_user_id)
        or exists (
          select 1
          from public.outing_groups og
          join public.group_members gm on gm.group_id = og.group_id
          where og.outing_id = p_outing.id and gm.user_id = p_user_id)
        -- Leaving a group doesn't take away outings you already joined.
        or exists (
          select 1 from public.outing_members m
          where m.outing_id = p_outing.id
            and m.user_id = p_user_id
            and m.status <> 'left')
      )
    )
  );
$$;

-- Same rule, starting from an outing id (for the tables that hang off outings).
create function private.can_see_outing_id(p_outing_id uuid, p_user_id uuid)
returns boolean
language sql stable security definer
set search_path = ''
as $$
  select coalesce(
    (select private.can_see_outing(o, p_user_id)
     from public.outings o where o.id = p_outing_id),
    false);
$$;

create function private.is_outing_host(p_outing_id uuid, p_user_id uuid)
returns boolean
language sql stable security definer
set search_path = ''
as $$
  select exists (
    select 1 from public.outings o
    where o.id = p_outing_id and o.host_id = p_user_id
  );
$$;

-- ---- Row-level security ---------------------------------------------------

alter table public.users enable row level security;
alter table public.groups enable row level security;
alter table public.group_members enable row level security;
alter table public.friendships enable row level security;
alter table public.outings enable row level security;
alter table public.outing_groups enable row level security;
alter table public.outing_recipients enable row level security;
alter table public.outing_members enable row level security;
alter table public.notifications enable row level security;
alter table public.reports enable row level security;
alter table public.blocks enable row level security;

-- Profiles: every signed-in student can see every profile (the column grants
-- below limit that to name, year, major and photo) and edit only their own.
create policy "Students can see profiles"
  on public.users for select to authenticated
  using (true);

create policy "Students edit their own profile"
  on public.users for update to authenticated
  using (id = (select auth.uid()))
  with check (id = (select auth.uid()));

-- Groups and their member lists are visible to members only. The invite code
-- is on the group row, so only members can read it.
create policy "Members can see their groups"
  on public.groups for select to authenticated
  using (private.is_group_member(id, (select auth.uid())));

create policy "Members can see who is in their groups"
  on public.group_members for select to authenticated
  using (private.is_group_member(group_id, (select auth.uid())));

-- You see friendships and requests you are part of.
create policy "Students can see their own friendships"
  on public.friendships for select to authenticated
  using ((select auth.uid()) in (requester_id, addressee_id));

-- Outings, and everything attached to them, follow the visibility rule.
create policy "Outings follow the visibility rule"
  on public.outings for select to authenticated
  using (private.can_see_outing(outings, (select auth.uid())));

create policy "Attendee lists follow the visibility rule"
  on public.outing_members for select to authenticated
  using (private.can_see_outing_id(outing_id, (select auth.uid())));

create policy "Group shares follow the visibility rule"
  on public.outing_groups for select to authenticated
  using (private.can_see_outing_id(outing_id, (select auth.uid())));

-- Only the host sees the full list of specific friends; each friend sees
-- only their own row.
create policy "Hosts and the friend themself can see a specific share"
  on public.outing_recipients for select to authenticated
  using (
    user_id = (select auth.uid())
    or private.is_outing_host(outing_id, (select auth.uid()))
  );

create policy "Students can see their own notifications"
  on public.notifications for select to authenticated
  using (user_id = (select auth.uid()));

create policy "Students can mark their own notifications read"
  on public.notifications for update to authenticated
  using (user_id = (select auth.uid()))
  with check (user_id = (select auth.uid()));

-- Reports go in and are never read back by the app.
create policy "Students can file reports"
  on public.reports for insert to authenticated
  with check (reporter_id = (select auth.uid()));

create policy "Students can see who they blocked"
  on public.blocks for select to authenticated
  using (blocker_id = (select auth.uid()));

-- ---- Grants ---------------------------------------------------------------
-- Supabase gives the anon and authenticated roles every privilege on new
-- tables by default and relies on policies alone. Take that back and hand
-- out only what the app uses, so a missing policy fails closed.
-- Signed-out visitors (anon) get nothing: every call needs a Berkeley student.

revoke all on all tables in schema public from anon, authenticated;

grant select on
  public.groups,
  public.group_members,
  public.friendships,
  public.outings,
  public.outing_groups,
  public.outing_recipients,
  public.outing_members,
  public.notifications,
  public.blocks
to authenticated;

-- Other students never get email, phone, notify_channel or push_token.
-- (Your own come from get_my_profile().)
grant select (id, name, year, major, avatar_url, created_at)
  on public.users to authenticated;
grant update (name, year, major, avatar_url)
  on public.users to authenticated;

grant update (read_at) on public.notifications to authenticated;
grant insert (outing_id, user_id, reason) on public.reports to authenticated;

-- ---- Realtime -------------------------------------------------------------
-- Live attendee lists and spot counts (F5). Skipped when the publication
-- doesn't exist, e.g. on a plain Postgres used for testing.

do $$
begin
  if exists (select 1 from pg_publication where pubname = 'supabase_realtime') then
    alter publication supabase_realtime add table public.outing_members;
    alter publication supabase_realtime add table public.outings;
  end if;
end;
$$;
