-- TagAlong · profile photos and social handles
--
--   users.photo_path   where the student's photo sits in the "avatars"
--                      storage bucket: "<their id>/<file name>". Null means
--                      the app shows their initials.
--   users.socials      the handles they chose to show, for example
--                      {"instagram": "maya.r", "other": "maya.dev"}.
--                      Any of instagram, linkedin, tiktok, x, threads,
--                      facebook, other. {} means none.
--
-- Both are optional and both are the student's own choice. Every signed-in
-- student can read them (they are on the profile); only the owner can
-- change them, through the same profiles view as name, year and major.
--
-- users.avatar_url still holds the Google account picture copied at
-- sign-up. The app does not show it: a photo here is one the student picked.

-- ---- Columns --------------------------------------------------------------

-- True for an object whose keys are known networks and whose values are
-- plain handles. A handle is letters, digits, dot, dash and underscore (no
-- links, so a profile can't point a known network's button somewhere else).
-- "other" is free text up to 100 characters, on one line.
create function private.socials_ok(p_socials jsonb)
returns boolean
language plpgsql immutable
set search_path = ''
as $$
declare
  v_key text;
  v_value jsonb;
  v_text text;
begin
  if p_socials is null or jsonb_typeof(p_socials) <> 'object' then
    return false;
  end if;
  for v_key, v_value in select e.key, e.value from jsonb_each(p_socials) e loop
    if v_key not in ('instagram', 'linkedin', 'tiktok', 'x', 'threads',
                     'facebook', 'other')
       or jsonb_typeof(v_value) <> 'string' then
      return false;
    end if;
    v_text := v_value #>> '{}';
    if v_key = 'other' then
      if v_text <> btrim(v_text)
         or char_length(v_text) not between 1 and 100
         or v_text ~ '[[:cntrl:]]' then
        return false;
      end if;
    elsif v_text !~ '^[A-Za-z0-9._-]{1,60}$' then
      return false;
    end if;
  end loop;
  return true;
end;
$$;

alter table public.users
  add column photo_path text,
  add column socials jsonb not null default '{}'::jsonb,
  -- A photo is always a file in the student's own folder, never a link to
  -- somewhere else.
  add constraint photo_is_in_your_own_folder check (
    photo_path is null
    or photo_path ~ ('^' || id::text || '/[A-Za-z0-9._-]{1,80}$')),
  add constraint socials_are_known_handles check (private.socials_ok(socials));

grant select (photo_path, socials) on public.users to authenticated;
grant update (photo_path, socials) on public.users to authenticated;

-- The same view as before, with the two new columns at the end.
create or replace view public.profiles
with (security_invoker = true)
as
select id, name, year, major, avatar_url, created_at, photo_path, socials
from public.users;

grant update (photo_path, socials) on public.profiles to authenticated;

-- ---- Where the photos are kept ----------------------------------------------
-- A public bucket: a photo is fetched by its address, like any picture on a
-- web page, and the address is only handed to signed-in students (it is in
-- photo_path). Small images only.

insert into storage.buckets (id, name, public, file_size_limit, allowed_mime_types)
values ('avatars', 'avatars', true, 2097152,
        array['image/jpeg', 'image/png', 'image/webp'])
on conflict (id) do update
  set public = excluded.public,
      file_size_limit = excluded.file_size_limit,
      allowed_mime_types = excluded.allowed_mime_types;

-- A student can add, list and delete files only in the folder named after
-- their own id. Nobody can change a file in place or touch another folder.
create policy "Students add photos to their own folder"
  on storage.objects for insert to authenticated
  with check (
    bucket_id = 'avatars'
    and (storage.foldername(name))[1] = (select auth.uid())::text);

create policy "Students list their own photo files"
  on storage.objects for select to authenticated
  using (
    bucket_id = 'avatars'
    and (storage.foldername(name))[1] = (select auth.uid())::text);

create policy "Students delete their own photo files"
  on storage.objects for delete to authenticated
  using (
    bucket_id = 'avatars'
    and (storage.foldername(name))[1] = (select auth.uid())::text);
