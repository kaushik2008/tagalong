-- TagAlong tables.
-- The nine tables from the PRD's data model, plus reports and blocks (P1).
-- Nothing here is readable or writable by the app until the next migration
-- adds row-level security and grants.

-- ---- Enums ----------------------------------------------------------------

-- Must match the Category enum in lib/models/category.dart.
create type public.outing_category as enum
  ('food', 'errands', 'trips', 'study', 'active', 'social', 'events', 'other');

create type public.notify_channel as enum ('app', 'text', 'call');
create type public.group_role as enum ('admin', 'member');
create type public.friendship_status as enum ('pending', 'accepted');
create type public.outing_status as enum ('active', 'cancelled');

-- 'left' instead of deleting the row: Realtime cannot apply row-level
-- security to deletes, so a delete would tell every subscriber who left what.
create type public.member_status as enum ('joined', 'requested', 'left');

create type public.notification_kind as enum ('invite', 'cancelled');
create type public.notification_status as enum
  ('queued', 'sent', 'failed', 'skipped');

-- ---- users ----------------------------------------------------------------
-- One row per Berkeley student, created by the handle_new_user trigger.
-- email, phone, notify_channel and push_token are private: other students
-- can only read the columns granted in the security migration.

create table public.users (
  id uuid primary key references auth.users (id) on delete cascade,
  email text not null unique,
  name text not null check (char_length(btrim(name)) between 1 and 80),
  -- Null until profile setup is finished.
  year text check (year in ('1st year', '2nd year', '3rd year', '4th year', 'Grad')),
  major text not null default '' check (char_length(major) <= 80),
  avatar_url text,
  -- E.164, e.g. +15105550123. Set only by the verify-phone Edge Function.
  phone text unique,
  phone_verified_at timestamptz,
  notify_channel public.notify_channel not null default 'app',
  sms_opt_in_at timestamptz,
  push_token text,
  created_at timestamptz not null default now(),
  constraint text_and_call_need_a_confirmed_phone check (
    notify_channel = 'app'
    or (phone is not null and phone_verified_at is not null and sms_opt_in_at is not null)
  )
);

-- ---- groups ---------------------------------------------------------------

create table public.groups (
  id uuid primary key default gen_random_uuid(),
  name text not null check (char_length(btrim(name)) between 1 and 40),
  invite_code text not null unique check (invite_code ~ '^[A-Z0-9]{6}$'),
  created_by uuid references public.users (id) on delete set null,
  created_at timestamptz not null default now()
);

create table public.group_members (
  group_id uuid not null references public.groups (id) on delete cascade,
  user_id uuid not null references public.users (id) on delete cascade,
  role public.group_role not null default 'member',
  joined_at timestamptz not null default now(),
  primary key (group_id, user_id)
);
create index group_members_user_idx on public.group_members (user_id);

-- ---- friendships ----------------------------------------------------------
-- One row per pair of students, whichever direction the request went.

create table public.friendships (
  id uuid primary key default gen_random_uuid(),
  requester_id uuid not null references public.users (id) on delete cascade,
  addressee_id uuid not null references public.users (id) on delete cascade,
  status public.friendship_status not null default 'pending',
  created_at timestamptz not null default now(),
  accepted_at timestamptz,
  check (requester_id <> addressee_id)
);
create unique index friendships_one_per_pair on public.friendships
  (least(requester_id, addressee_id), greatest(requester_id, addressee_id));
create index friendships_requester_idx on public.friendships (requester_id);
create index friendships_addressee_idx on public.friendships (addressee_id);

-- ---- outings --------------------------------------------------------------
-- One posted outing, or one date of a repeating series.

create table public.outings (
  id uuid primary key default gen_random_uuid(),
  host_id uuid not null references public.users (id) on delete cascade,
  what text not null check (char_length(btrim(what)) between 1 and 100),
  category public.outing_category not null,
  place_name text not null check (char_length(btrim(place_name)) between 1 and 120),
  place_address text not null default '' check (char_length(place_address) <= 200),
  lat double precision not null check (lat between -90 and 90),
  lng double precision not null check (lng between -180 and 180),
  starts_at timestamptz not null,
  expected_size integer not null check (expected_size between 2 and 20),
  -- Blocks joins once expected_size people are going.
  hard_limit boolean not null default false,
  -- Joins wait for the host to accept them (F9).
  requires_approval boolean not null default false,
  -- Who sees it. Everyone, or any mix of: all friends, specific friends
  -- (outing_recipients) and groups (outing_groups).
  is_public boolean not null default true,
  share_with_friends boolean not null default false,
  -- Per person, information only. Null = not given, 0 = free.
  estimated_cost numeric(5, 2) check (estimated_cost between 0 and 999.99),
  -- ISO weekdays, 1 = Monday to 7 = Sunday. Empty for a one-time outing.
  repeat_days smallint[] not null default '{}'
    check (repeat_days <@ array[1, 2, 3, 4, 5, 6, 7]::smallint[]),
  -- Shared by every date of a repeating outing.
  series_id uuid,
  status public.outing_status not null default 'active',
  created_at timestamptz not null default now(),
  constraint everyone_is_not_combined_with_friends
    check (not (is_public and share_with_friends))
);
create index outings_starts_at_idx on public.outings (starts_at);
create index outings_host_idx on public.outings (host_id);
create index outings_series_idx on public.outings (series_id) where series_id is not null;

-- Which groups an outing is shared with.
create table public.outing_groups (
  outing_id uuid not null references public.outings (id) on delete cascade,
  group_id uuid not null references public.groups (id) on delete cascade,
  primary key (outing_id, group_id)
);
create index outing_groups_group_idx on public.outing_groups (group_id);

-- Specific friends an outing is shared with.
create table public.outing_recipients (
  outing_id uuid not null references public.outings (id) on delete cascade,
  user_id uuid not null references public.users (id) on delete cascade,
  primary key (outing_id, user_id)
);
create index outing_recipients_user_idx on public.outing_recipients (user_id);

-- Who's going. The host gets a row when the outing is created.
create table public.outing_members (
  outing_id uuid not null references public.outings (id) on delete cascade,
  user_id uuid not null references public.users (id) on delete cascade,
  status public.member_status not null default 'joined',
  joined_at timestamptz not null default now(),
  primary key (outing_id, user_id)
);
create index outing_members_user_idx on public.outing_members (user_id);

-- ---- notifications --------------------------------------------------------
-- One row per person told about an outing. The unique constraint is what
-- stops anyone being alerted twice for the same outing.

create table public.notifications (
  id uuid primary key default gen_random_uuid(),
  outing_id uuid not null references public.outings (id) on delete cascade,
  user_id uuid not null references public.users (id) on delete cascade,
  kind public.notification_kind not null default 'invite',
  channel public.notify_channel not null default 'app',
  status public.notification_status not null default 'queued',
  -- Twilio or Firebase message id; 'device' when the host's phone sent it.
  provider_id text,
  read_at timestamptz,
  created_at timestamptz not null default now(),
  unique (outing_id, user_id, kind)
);
create index notifications_user_idx on public.notifications (user_id, created_at desc);

-- ---- reports and blocks (F9) ----------------------------------------------

create table public.reports (
  id uuid primary key default gen_random_uuid(),
  reporter_id uuid not null default auth.uid() references public.users (id) on delete cascade,
  outing_id uuid references public.outings (id) on delete cascade,
  user_id uuid references public.users (id) on delete cascade,
  reason text not null check (char_length(btrim(reason)) between 1 and 500),
  created_at timestamptz not null default now(),
  constraint report_is_about_one_thing check (num_nonnulls(outing_id, user_id) = 1)
);

create table public.blocks (
  blocker_id uuid not null references public.users (id) on delete cascade,
  blocked_id uuid not null references public.users (id) on delete cascade,
  created_at timestamptz not null default now(),
  primary key (blocker_id, blocked_id),
  check (blocker_id <> blocked_id)
);
create index blocks_blocked_idx on public.blocks (blocked_id);
