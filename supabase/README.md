# TagAlong backend (Supabase)

Everything the database and server need: tables, security rules, database
functions and four Edge Functions. The Flutter app talks to it through one
file, `lib/data/supabase_backend.dart`, when it is run with `env.json`.

```
supabase/
  migrations/
    …01_tables.sql     11 tables and their constraints
    …02_security.sql   the visibility rule, row-level security, grants, Realtime
    …03_outings.sql    feed, post, edit, cancel, join, leave
    …04_people.sql     sign-up trigger, profiles, friends, groups, block
    …05_alerts.sql     who gets alerted and how; who may call what
  functions/
    notify-outing/     sends pushes, texts and calls for a new outing
    notify-request/    pushes "asked to join", "accepted" and "declined"
    verify-phone/      confirms a phone number with a one-time code
    twilio-inbound/    a STOP reply switches someone back to app alerts
    places-search/     Google Places search, with the key kept on the server
  seed.sql             optional demo students, groups and outings
  tests/rules_test.sql checks that the rules hold
```

## Set it up

You need a free Supabase project. Node is already installed, so the Supabase
CLI runs through `npx` with nothing to install.

1. **Create a project** at supabase.com and note its project ref (the id in
   its URL).

2. **Apply the migrations.** Run these inside the `tagalong_app` folder, not
   the `TagALong` folder above it: the CLI looks for `supabase/` in the folder
   you are in.

   ```
   cd tagalong_app
   npx supabase login
   npx supabase link --project-ref YOUR_PROJECT_REF
   npx supabase db push --remote
   ```

   `--remote` matters. Without it `db push` targets a local database that
   needs Docker, and fails with "failed to connect to postgres … 127.0.0.1".

   Or paste the five files in `migrations/` into the dashboard's SQL editor,
   in order.

3. **Check the rules.** Run `tests/rules_test.sql` (the command is under "How
   this was tested" below, or paste it into the SQL editor). It signs in as
   several made-up students, tries to break each rule, and rolls everything
   back. No error means every check passed.

4. **Turn on Google sign-in.** Three places:

   - *Google Cloud Console:* create an OAuth client (type: Web application)
     with the authorized redirect URI
     `https://YOUR_PROJECT_REF.supabase.co/auth/v1/callback`.
   - *Supabase dashboard, Authentication → Providers → Google:* turn it on and
     paste in the client id and secret. Until this is done, "Continue with
     Google" lands on a page saying `provider is not enabled`.
   - *Supabase dashboard, Authentication → URL Configuration:* tell Supabase
     where sign-in may return to.

     **Site URL:** `https://tagalong-drab.vercel.app` (the live site). This
     is where Supabase sends anyone whose return address it doesn't accept.

     **Redirect URLs:** one line for every other place the app runs:

     ```
     https://tagalong-drab.vercel.app/**
     http://localhost:3000/**
     http://localhost:8123/**
     edu.berkeley.tagalong://login-callback
     ```

     The second is `flutter run` on the web, the third is the local preview
     of a built site, the fourth is the phone apps.

     If signing in on one address lands you on another (the live site sending
     you to `localhost:3000`, say), the address you started from isn't
     accepted: its line is missing or misspelled, and Supabase fell back to
     the Site URL. A `/**` line matches `https://site/` and everything under
     it, but not a bare `https://site`, which is why the app always sends an
     address ending in a path.

   Non-Berkeley accounts are rejected by the database itself (the
   `handle_new_user` trigger), whatever the app does.

5. **Tell the app where the project is.** Put the project URL and public key
   in `tagalong_app/env.json` (never the service-role key):

   ```json
   {
     "SUPABASE_URL": "https://YOUR_PROJECT_REF.supabase.co",
     "SUPABASE_ANON_KEY": "your publishable or anon key"
   }
   ```

6. **Optional: demo data.** Paste `seed.sql` into the SQL editor so the feed
   isn't empty. The top of the file says what it adds and how to remove it.

7. **Deploy the Edge Functions.** All four at once:

   ```
   npx supabase functions deploy --use-api
   ```

   `--use-api` bundles them on Supabase's side, so Docker isn't needed. Run
   it again after changing a function.

8. **Add secrets** for the services you have. Each one is optional; without
   it that feature falls back as shown.

   | Secret | Used by | Without it |
   | --- | --- | --- |
   | `TWILIO_ACCOUNT_SID`, `TWILIO_AUTH_TOKEN`, `TWILIO_FROM_NUMBER` | notify-outing | Free mode: texts are handed to the host's phone to send, calls become app notifications |
   | `TWILIO_VERIFY_SERVICE_SID` | verify-phone | Phone numbers can't be confirmed, so everyone stays on app notifications |
   | `TWILIO_WEBHOOK_URL` | twilio-inbound | Set it to the function's public URL, the same one you give Twilio |
   | `FCM_SERVICE_ACCOUNT` | notify-outing | No phone notifications; alerts still appear in the app's inbox. Its value is the whole service-account JSON file from Firebase; paste it in the dashboard under Edge Functions → Secrets |
   | `GOOGLE_PLACES_API_KEY` | places-search | "Where" suggests from the app's built-in list of Berkeley places, and takes free text. The key is a Google Cloud API key with "Places API (New)" enabled |

   ```
   npx supabase secrets set TWILIO_ACCOUNT_SID=AC… TWILIO_AUTH_TOKEN=…
   ```

   Only the project URL and the public anon key ever go in the Flutter app.
   The secrets above and the service-role key stay in Supabase.

## What the app calls

Every call is in `lib/data/supabase_backend.dart`.

| The app wants to… | It calls | PRD |
| --- | --- | --- |
| Load what the student may see | `get_my_profile()`, then plain reads of `profiles`, `groups` (with members), `friendships`, `blocks` and `outings` (with attendees and who it's shared with) | F4 to F7, F10 |
| Decide what is in the feed and map, and in what order | `feed_outings` (tab, time window, categories, friends going and sort, in one query; outings that have already started come last; an outing is listed until 2 hours after it starts, or until it ends if later; `p_past` returns the ones that have left the feed instead, back to 30 days ago, latest first) | F4 |
| Post, edit, cancel | `create_outing`, `update_outing`, `cancel_outing` (the first two take an optional end: `p_ends_at`, and `p_has_end_time` = false for a range of dates with no end time) | F2 |
| Join (or ask to), leave | `join_outing`, `leave_outing` | F5, F9 |
| Accept or decline someone asking to join | `respond_join_request` | F9 |
| Send the phone notification for a request or an answer | the `notify-request` Edge Function | F9 |
| Search for a place | the `places-search` Edge Function | F2 |
| Hear about changes live | Realtime on `outings`, `outing_members` and `notifications` | F5, F12 |
| Show the inbox, mark it read | a read of `notifications`, and an update of `read_at` | F12 |
| Register a phone for notifications | `set_push_token` | F12 |
| Alert the people it was shared with | the `notify-outing` Edge Function | F12 |
| Text them from the host's phone when there is no Twilio account | `claim_device_sms_targets` | F12 |
| Edit name, year, major, social handles | an update on the `profiles` view (`socials` is one object, e.g. `{"instagram": "maya.r"}`) | F7 |
| Add, change or remove a profile photo | an upload to the `avatars` Storage bucket (own folder only), then `photo_path` on the `profiles` view | F7 |
| Profile counts | `profile_stats` | F7, F10 |
| The Friends page: outings a friend is going to and you aren't | `friends_outings` (upcoming, with room, soonest first, 3 at most) | F10 |
| The Friends page: students you might add | `people_you_may_know` (groups in common first, then a shared upcoming outing; never friends, pending requests or blocks) | F10 |
| Choose app, text or call | `set_notify_channel`, the `verify-phone` Edge Function | F11 |
| Groups | `create_group`, `join_group`, `reset_invite_code`, `remove_group_member` | F6 |
| Friends | `send_friend_request`, `respond_friend_request`, `remove_friend` | F10 |
| Block, report | `block_user`, `unblock_user`, an insert into `reports` | F9 |

Written and tested in the database but not called by the app:
`friend_status`, `mutual_friend_count` and `hosted_count` (the app gets the
same numbers from `profile_stats` and its own copy of the data).

Each function's parameters are listed at the top of its definition in the
migration files. Errors come back as a sentence the app can show as is
("This outing is full.").

## The rules, and where each one lives

- **Berkeley only:** `handle_new_user` in `…04_people.sql`.
- **Who can see an outing:** `private.can_see_outing` in `…02_security.sql`.
  Public, or you host it, or you already joined it, or you're in one of its
  groups, or you're one of its specific friends, or it's shared with all
  friends and the host is your friend. A block in either direction hides it.
  The policies on outings, attendee lists and the card view all use this one
  function, and Realtime follows the same policies.
- **Private profile fields:** other students can read only name, year, major
  and photo (column grants in `…02_security.sql`). Phone numbers leave the
  database in exactly one place, `claim_device_sms_targets`, and only to the
  host of an outing that person was invited to.
- **Hard limit:** `join_outing` locks the outing row while it counts, so two
  people can't take the last spot.
- **Who has to ask to join:** an outing open to everyone always has
  `requires_approval` on; with friends or groups it is the host's choice. A
  trigger on `outings` (`…27000002_public_outings_need_approval.sql`) switches
  it on for every public row however it was written, and a check constraint
  backs it up. `join_outing` then records a request instead of a join, and
  the host answers with `respond_join_request`.
- **Request notifications:** `join_outing` writes a `join_request`
  notification for the host, and `respond_join_request` writes
  `request_accepted` or `request_declined` for the person who asked
  (`…27000004_request_notifications.sql`). `notifications.actor_id` says who
  asked or who answered. The `notify-request` function then sends the phone
  notification; `claim_request_notifications` hands each one to it once.
- **Repeating outings:** `create_outing` makes one outing per matching date
  for 4 weeks, in Pacific time so the hour survives daylight saving.
- **Alerts:** `queue_outing_notifications` in `…05_alerts.sql`. One per person
  per outing, never the host, nothing for public outings, first date only
  for a series, 5 outings per host per day, quiet hours 10 PM to 8 AM.
- **Limits:** 20 pending friend requests; group sizes 2 to 20; cost up to
  $999.99; outings must start in the future.

Signed-out visitors can read and call nothing. Signed-in students can read
only through the policies and can change data only through the functions
(plus their own profile, marking their notifications read, and filing
reports).

## Where this differs from the PRD

- **Editing is a function** (`update_outing`), not a direct table update, so
  changing who sees an outing is checked the same way as when posting.
- **Leaving sets a member's status to `left`** instead of deleting the row.
  Realtime can't apply security rules to deletes, so a delete would tell
  every subscriber who left which outing.
- **Extra columns:** `outings.place_address` (the app shows it under the
  place name), `outings.requires_approval` (the "approve requests" switch
  from F9), `notifications.kind` (so a cancellation notice doesn't collide
  with the invite) and `notifications.read_at`.
- **Public outings always need approval.** The PRD makes "approve requests"
  an optional switch on any outing (F9) and joining one tap (F5). Here an
  outing open to all of Berkeley always asks the host first; one tap to join
  is for outings shared with friends or groups, unless the host asks for
  approval there too.
- **Blocking hides both ways.** The PRD says you stop seeing their outings;
  here they also stop seeing yours, and can't send you a friend request.
- **More functions than the PRD's 17:** 27 database functions, 2 views and 5
  Edge Functions.

## How this was tested

The migrations, `seed.sql` (run twice) and `tests/rules_test.sql` all run
clean on an embedded Postgres with a small stand-in for Supabase's `auth`
schema and roles. Deliberately breaking five rules (the visibility rule, the
hard limit, the Berkeley check, blocking, and the phone column grant) made
the tests fail each time. The Edge Functions pass Deno's type check, and the
Twilio signature check reproduces the example in Twilio's documentation.

On 2026-11-26 the migrations were applied to the real Supabase project
(Postgres 17.12) and the rule tests passed there too, leaving nothing behind.
To run them again from the `tagalong_app` folder:

```
npx supabase db query --remote -f supabase/tests/rules_test.sql
```

No error means every check passed; a broken rule prints the failed check.

The app's side was checked against the live project too: every read, update
and function call it makes was sent with only the public key. Each was
recognised (right names, arguments and joins) and refused, since signed-out
callers are allowed nothing.

The Edge Functions are deployed and were called without a signed-in user:
each one starts, the three app-facing ones refuse callers who aren't signed
in, and the Twilio webhook answers "not set up" until its secrets exist.

Sign-in, profile setup and posting have been used for real by the project
owner. Not tested: Realtime delivery, the Edge Functions called by a
signed-in student, and real Twilio, Firebase and Google Places calls.
