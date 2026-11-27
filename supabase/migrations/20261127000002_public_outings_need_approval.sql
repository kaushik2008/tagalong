-- Outings open to all of Berkeley always ask the host first.
--
-- "Approve requests" (F9) used to be the host's choice on every outing. Now:
--   * shared with Everyone: always on. Tapping Join sends a request, and the
--     person is going once the host accepts.
--   * shared only with friends or groups: still the host's choice.
--
-- The rule lives in one place, a trigger on the table, so it holds however a
-- row is written: create_outing, update_outing, the seed, the SQL editor, or
-- an older copy of the app that still sends "no approval" for a public
-- outing. People who had already joined a public outing stay joined.

create function private.public_outings_need_approval()
returns trigger
language plpgsql
set search_path = ''
as $$
begin
  if new.is_public then
    new.requires_approval := true;
  end if;
  return new;
end;
$$;

create trigger public_outings_need_approval
  before insert or update on public.outings
  for each row execute function private.public_outings_need_approval();

-- Bring the outings that are already there in line...
update public.outings
set requires_approval = true
where is_public and not requires_approval;

-- ...and have the table itself refuse anything else, should the trigger ever
-- be dropped.
alter table public.outings
  add constraint public_outings_need_approval
  check (not is_public or requires_approval);
