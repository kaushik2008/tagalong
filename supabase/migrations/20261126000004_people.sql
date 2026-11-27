-- TagAlong people: sign-in, profiles, groups, friends and safety.
--
-- Functions the app calls (supabase.rpc):
--   get_my_profile()           F1, F7  your own row, private fields included
--   set_notify_channel()       F11
--   set_push_token()           F12
--   profile_stats()            F7, F10 counts and friend status for a profile
--   create_group()             F6
--   join_group()               F6
--   reset_invite_code()        F6      admins only
--   remove_group_member()      F6      admins remove others; anyone can leave
--   send_friend_request()      F10
--   respond_friend_request()   F10     accept, decline or cancel
--   remove_friend()            F10
--   friend_status()            F10
--   mutual_friend_count()      F10
--   block_user(), unblock_user() F9
-- Name, year and major are plain updates on the profiles view.
-- Reports are plain inserts into the reports table.

-- ---- Sign-in --------------------------------------------------------------
-- Runs when Supabase Auth creates an account. Any email that isn't
-- @berkeley.edu fails here, on the server, which cancels the sign-up.

create function public.handle_new_user()
returns trigger
language plpgsql security definer
set search_path = ''
as $$
begin
  if new.email is null or lower(new.email) not like '%@berkeley.edu' then
    raise exception 'Only @berkeley.edu accounts can sign in.'
      using errcode = '42501';
  end if;

  insert into public.users (id, email, name, avatar_url)
  values (
    new.id,
    lower(new.email),
    left(coalesce(
      nullif(btrim(new.raw_user_meta_data ->> 'full_name'), ''),
      nullif(btrim(new.raw_user_meta_data ->> 'name'), ''),
      split_part(new.email, '@', 1)), 80),
    coalesce(
      new.raw_user_meta_data ->> 'avatar_url',
      new.raw_user_meta_data ->> 'picture'));
  return new;
end;
$$;

create trigger on_auth_user_created
  after insert on auth.users
  for each row execute function public.handle_new_user();

-- ---- Profiles -------------------------------------------------------------

-- What other students can see of a person. Updating your own name, year or
-- major goes through this view; row-level security keeps it to your own row.
create view public.profiles
with (security_invoker = true)
as
select id, name, year, major, avatar_url, created_at
from public.users;

-- Your own row, including the private fields nobody else can read.
create function public.get_my_profile()
returns public.users
language sql stable security definer
set search_path = ''
as $$
  select u.* from public.users u where u.id = auth.uid();
$$;

-- App notification, text or call. Text and call need a phone number that was
-- confirmed with a one-time code and an opt-in (the verify-phone function).
create function public.set_notify_channel(p_channel public.notify_channel)
returns void
language plpgsql security definer
set search_path = ''
as $$
declare
  v_uid uuid := private.current_user_id();
begin
  if p_channel <> 'app' and not exists (
    select 1 from public.users u
    where u.id = v_uid
      and u.phone is not null
      and u.phone_verified_at is not null
      and u.sms_opt_in_at is not null
  ) then
    raise exception 'Confirm a phone number first.';
  end if;
  update public.users set notify_channel = p_channel where id = v_uid;
end;
$$;

-- Saves this device's Firebase token so app notifications can reach it.
create function public.set_push_token(p_token text)
returns void
language plpgsql security definer
set search_path = ''
as $$
declare
  v_uid uuid := private.current_user_id();
begin
  update public.users set push_token = nullif(btrim(p_token), '') where id = v_uid;
end;
$$;

-- ---- Friends --------------------------------------------------------------

-- 'self', 'friends', 'requested' (you asked), 'incoming' (they asked) or 'none'.
create function public.friend_status(p_user_id uuid)
returns text
language sql stable security definer
set search_path = ''
as $$
  select case
    when p_user_id = auth.uid() then 'self'
    else coalesce((
      select case
        when f.status = 'accepted' then 'friends'
        when f.requester_id = auth.uid() then 'requested'
        else 'incoming'
      end
      from public.friendships f
      where (f.requester_id = auth.uid() and f.addressee_id = p_user_id)
         or (f.requester_id = p_user_id and f.addressee_id = auth.uid())
    ), 'none')
  end;
$$;

create function private.friend_ids(p_user_id uuid)
returns setof uuid
language sql stable security definer
set search_path = ''
as $$
  select case when f.requester_id = p_user_id then f.addressee_id
              else f.requester_id end
  from public.friendships f
  where f.status = 'accepted' and p_user_id in (f.requester_id, f.addressee_id);
$$;

create function public.mutual_friend_count(p_user_id uuid)
returns integer
language sql stable security definer
set search_path = ''
as $$
  select count(*)::integer from (
    select private.friend_ids(auth.uid())
    intersect
    select private.friend_ids(p_user_id)
  ) mutual;
$$;

-- The numbers on a profile page, in one call.
create function public.profile_stats(p_user_id uuid)
returns table (
  hosted integer,
  joined integer,
  friends integer,
  mutual_friends integer,
  friend_status text)
language sql stable security definer
set search_path = ''
as $$
  select
    public.hosted_count(p_user_id),
    (select count(*)::integer
     from public.outing_members m
     join public.outings o on o.id = m.outing_id
     where m.user_id = p_user_id and m.status = 'joined'
       and o.host_id <> p_user_id and o.status = 'active'),
    (select count(*)::integer from private.friend_ids(p_user_id)),
    public.mutual_friend_count(p_user_id),
    public.friend_status(p_user_id)
  where auth.uid() is not null;
$$;

-- Sends a friend request. If they already asked you, this accepts theirs.
-- At most 20 pending sent requests, to stop spam.
create function public.send_friend_request(p_user_id uuid)
returns text
language plpgsql security definer
set search_path = ''
as $$
declare
  v_uid uuid := private.current_user_id();
  v_existing public.friendships;
begin
  if p_user_id = v_uid then
    raise exception 'That''s you.';
  end if;
  if not exists (select 1 from public.users u where u.id = p_user_id) then
    raise exception 'We couldn''t find that student.';
  end if;
  if private.is_blocked_between(v_uid, p_user_id) then
    raise exception 'You can''t send this request.';
  end if;

  select * into v_existing from public.friendships f
  where (f.requester_id = v_uid and f.addressee_id = p_user_id)
     or (f.requester_id = p_user_id and f.addressee_id = v_uid);
  if found then
    if v_existing.status = 'pending' and v_existing.addressee_id = v_uid then
      update public.friendships
      set status = 'accepted', accepted_at = now()
      where id = v_existing.id;
      return 'friends';
    end if;
    return case when v_existing.status = 'accepted' then 'friends' else 'requested' end;
  end if;

  if (select count(*) from public.friendships f
      where f.requester_id = v_uid and f.status = 'pending') >= 20 then
    raise exception 'You have 20 pending requests. Wait for some replies.';
  end if;

  insert into public.friendships (requester_id, addressee_id)
  values (v_uid, p_user_id);
  return 'requested';
end;
$$;

-- p_accept = true: accept a request sent to you (only the recipient can).
-- p_accept = false: decline a request sent to you, or cancel one you sent.
create function public.respond_friend_request(p_user_id uuid, p_accept boolean)
returns void
language plpgsql security definer
set search_path = ''
as $$
declare
  v_uid uuid := private.current_user_id();
begin
  if p_accept then
    update public.friendships
    set status = 'accepted', accepted_at = now()
    where requester_id = p_user_id and addressee_id = v_uid and status = 'pending';
    if not found then
      raise exception 'That request is no longer waiting.';
    end if;
  else
    delete from public.friendships f
    where f.status = 'pending'
      and ((f.requester_id = p_user_id and f.addressee_id = v_uid)
        or (f.requester_id = v_uid and f.addressee_id = p_user_id));
  end if;
end;
$$;

create function public.remove_friend(p_user_id uuid)
returns void
language plpgsql security definer
set search_path = ''
as $$
declare
  v_uid uuid := private.current_user_id();
begin
  delete from public.friendships f
  where f.status = 'accepted'
    and ((f.requester_id = p_user_id and f.addressee_id = v_uid)
      or (f.requester_id = v_uid and f.addressee_id = p_user_id));
end;
$$;

-- ---- Safety ---------------------------------------------------------------

-- Hides each of you from the other's outings, and removes the friendship
-- and any pending request between you. They aren't told.
create function public.block_user(p_user_id uuid)
returns void
language plpgsql security definer
set search_path = ''
as $$
declare
  v_uid uuid := private.current_user_id();
begin
  if p_user_id = v_uid then
    raise exception 'That''s you.';
  end if;
  insert into public.blocks (blocker_id, blocked_id)
  values (v_uid, p_user_id)
  on conflict do nothing;
  delete from public.friendships f
  where (f.requester_id = p_user_id and f.addressee_id = v_uid)
     or (f.requester_id = v_uid and f.addressee_id = p_user_id);
end;
$$;

create function public.unblock_user(p_user_id uuid)
returns void
language plpgsql security definer
set search_path = ''
as $$
declare
  v_uid uuid := private.current_user_id();
begin
  delete from public.blocks where blocker_id = v_uid and blocked_id = p_user_id;
end;
$$;

-- ---- Groups ---------------------------------------------------------------

-- Six characters with the look-alikes (0/O, 1/I) left out.
create function private.new_invite_code()
returns text
language plpgsql volatile security definer
set search_path = ''
as $$
declare
  v_alphabet constant text := 'ABCDEFGHJKLMNPQRSTUVWXYZ23456789';
  v_bytes bytea;
  v_code text;
begin
  loop
    v_bytes := uuid_send(gen_random_uuid()); -- the first 6 bytes are random
    v_code := '';
    for i in 0 .. 5 loop
      v_code := v_code || substr(v_alphabet, 1 + get_byte(v_bytes, i) % 32, 1);
    end loop;
    exit when not exists (select 1 from public.groups g where g.invite_code = v_code);
  end loop;
  return v_code;
end;
$$;

-- Creates a group. Whoever creates it is its admin.
create function public.create_group(p_name text)
returns public.groups
language plpgsql security definer
set search_path = ''
as $$
declare
  v_uid uuid := private.current_user_id();
  v_group public.groups;
begin
  if char_length(btrim(coalesce(p_name, ''))) = 0 then
    raise exception 'Give the group a name.';
  end if;
  if char_length(btrim(p_name)) > 40 then
    raise exception 'Keep the name under 40 characters.';
  end if;
  insert into public.groups (name, invite_code, created_by)
  values (btrim(p_name), private.new_invite_code(), v_uid)
  returning * into v_group;
  insert into public.group_members (group_id, user_id, role)
  values (v_group.id, v_uid, 'admin');
  return v_group;
end;
$$;

-- Joins with the 6-character code (the invite link carries the same code).
create function public.join_group(p_code text)
returns public.groups
language plpgsql security definer
set search_path = ''
as $$
declare
  v_uid uuid := private.current_user_id();
  v_group public.groups;
begin
  select * into v_group from public.groups g
  where g.invite_code = upper(btrim(coalesce(p_code, '')));
  if not found then
    raise exception 'No group has that code.';
  end if;
  insert into public.group_members (group_id, user_id)
  values (v_group.id, v_uid)
  on conflict do nothing;
  return v_group;
end;
$$;

-- Admins only. The old code and link stop working; members stay.
create function public.reset_invite_code(p_group_id uuid)
returns text
language plpgsql security definer
set search_path = ''
as $$
declare
  v_uid uuid := private.current_user_id();
  v_code text;
begin
  if not private.is_group_admin(p_group_id, v_uid) then
    raise exception 'Only admins can reset the code.' using errcode = '42501';
  end if;
  v_code := private.new_invite_code();
  update public.groups set invite_code = v_code where id = p_group_id;
  return v_code;
end;
$$;

-- Admins remove other members; anyone can remove themself (leave).
-- Outings a person already joined stay theirs. If the last admin leaves, the
-- longest-standing member becomes admin; an empty group is deleted.
create function public.remove_group_member(p_group_id uuid, p_user_id uuid)
returns void
language plpgsql security definer
set search_path = ''
as $$
declare
  v_uid uuid := private.current_user_id();
begin
  if p_user_id <> v_uid and not private.is_group_admin(p_group_id, v_uid) then
    raise exception 'Only admins can remove members.' using errcode = '42501';
  end if;
  if p_user_id = v_uid and not private.is_group_member(p_group_id, v_uid) then
    return;
  end if;

  delete from public.group_members
  where group_id = p_group_id and user_id = p_user_id;

  if not exists (select 1 from public.group_members gm where gm.group_id = p_group_id) then
    delete from public.groups where id = p_group_id;
  elsif not exists (
    select 1 from public.group_members gm
    where gm.group_id = p_group_id and gm.role = 'admin'
  ) then
    update public.group_members gm set role = 'admin'
    where gm.group_id = p_group_id
      and gm.user_id = (
        select gm2.user_id from public.group_members gm2
        where gm2.group_id = p_group_id
        order by gm2.joined_at, gm2.user_id
        limit 1);
  end if;
end;
$$;

-- ---- Grants ---------------------------------------------------------------

revoke all on public.profiles from anon, authenticated;
grant select on public.profiles to authenticated;
grant update (name, year, major, avatar_url) on public.profiles to authenticated;
