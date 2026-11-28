# TagAlong

A Berkeley-only board where students post outings and other students join
them. One Flutter codebase for the web, Android and iPhone, with a Supabase
backend, built from the PRD and the "TagAlong — Final Project Design" Figma
file.

## Run it

Open this folder (`tagalong_app`) in VS Code, install the recommended Flutter
extension when prompted, pick a device in the bottom-right corner (Chrome or an
Android emulator) and press **F5**. Saving a file hot-reloads the running app.

The app runs in one of two modes, chosen by the launch configuration:

| Configuration | Mode | What it does |
| --- | --- | --- |
| TagAlong | Connected | Reads `env.json`, signs in with Google, data lives in Supabase |
| TagAlong in Chrome | Connected | Same, always in Chrome |
| TagAlong demo (no server) | Demo | Built-in data in memory, nothing saved |
| TagAlong demo (no server, skip sign-in) | Demo | Same, starting on the feed |

From a terminal:

```
flutter run -d chrome --web-port=3000 --dart-define-from-file=env.json
flutter run -d chrome --dart-define=START_SIGNED_IN=true
flutter analyze
flutter test
```

**Connected mode** needs `env.json` (your Supabase URL and public key; it is
in `.gitignore`) and Google sign-in turned on in Supabase. On the web it runs
on port 3000, because Google sign-in only returns to addresses listed in
Supabase. `supabase/README.md` has the setup steps.

**Demo mode** needs nothing. At its sign-in screen, `kaushik@berkeley.edu` is
a demo student with friends, groups and outings already set up; any other
`@berkeley.edu` address goes through profile setup. The invite code `SHOW26`
joins a group the demo student isn't in yet.

## Where things are

| To change… | Edit |
| --- | --- |
| A colour, text style, border or shadow | `lib/theme.dart` (the rules behind them are in `DESIGN.md`) |
| The pressed-in "stamp" effect, the navy highlight card | `lib/widgets/stamp.dart` |
| A screen | `lib/screens/` — one file per Figma frame |
| A reusable piece (outing card, chip, button, avatar, list row, bottom nav) | `lib/widgets/` |
| How the website fits its window (side menu, columns, map by the feed) | `lib/widgets/wide.dart`, `lib/widgets/side_nav.dart`, and `AppPage` in `lib/widgets/page.dart` |
| The date and time pop-ups | `lib/widgets/pickers.dart` |
| The crop pop-up for a profile photo | `lib/widgets/photo_crop.dart` |
| Profile photo and social handles | `lib/widgets/profile_photo.dart`, `lib/widgets/socials.dart`, `lib/models/social.dart` |
| The post/edit form fields | `lib/widgets/outing_form.dart` |
| Routes and which screens show the bottom nav (or the side menu) | `lib/router.dart` |
| What the app holds and how it stays in step with the server | `lib/data/repo.dart` |
| A call to Supabase | `lib/data/supabase_backend.dart` — every one is in this file |
| The notifications inbox | `lib/screens/notifications.dart` |
| Phone notifications | `lib/services/push.dart` |
| Where distances are measured from | `lib/services/location.dart` |
| Texting from the host's phone | `lib/services/texting.dart` |
| The Accept / Decline card | `lib/widgets/request_card.dart` |
| The Friends page (requests, friends, friends' outings, suggestions) | `lib/screens/friends.dart`; its two lists are `friendsOutings` and `suggestions` in `lib/data/repo.dart` |
| The app icon (Android and web) | `tool/make_icons.py`, then run `python tool/make_icons.py` |
| How rows from Supabase become outings, groups and people | `lib/data/snapshot.dart` |
| A rule (who can see an outing, hard limits, invite codes) | `supabase/migrations/` (and `repo.dart` for demo mode) |
| The demo people, groups and outings | `lib/data/seed.dart` (demo mode), `supabase/seed.sql` (database) |
| Places the "Where" field suggests | `lib/data/places.dart` |
| An icon | `lib/widgets/app_icon.dart` (the Phosphor icon set) |
| Categories, notification channels, feed filters | `lib/models/category.dart` |

## How the app and the server fit together

Screens never talk to Supabase. They read from the `Repo`
(`RepoScope.of(context)`), which holds a copy of everything the signed-in
student may see and rebuilds the screens when it changes.

- **Loading:** after sign-in the Repo loads that copy in one go. The
  database's security rules decide what is in it, so a private outing is never
  sent to someone who shouldn't see it.
- **Changing:** every change (post, join, add friend…) calls a database
  function, which checks the rules. Then the Repo reloads. A refusal comes
  back as a sentence and is shown as is ("This outing is full.").
- **The feed:** the tab, every filter chip and the sort are applied by the
  database in one query (`feed_outings`). It answers with which outings to
  show and in what order; their details come from the local copy. While the
  answer is on its way, or if it can't be fetched, the same filters are
  applied locally so the list is never blank.
- **Staying live:** Supabase Realtime tells the Repo when an outing or
  attendee list changes, and it reloads. As a safety net it also reloads every
  20 seconds. That stops while the app is off screen (phones cut off the
  network for apps in the background) and it reloads the moment you come back.

## What works, and what doesn't yet

Connected to Supabase: sign-in, profiles, the feed and map, posting, editing,
cancelling, joining, "approve requests", groups, friends, blocking, reports,
the notification preference, and alerts.

**Who has to ask to join:** an outing open to everyone always asks the host
first. Join reads "Ask to join", and the person waits until the host taps
Accept or Decline on the outing's page. For an outing shared only with
friends or groups it's the host's choice: the "Approve each person before
they join" box under "Who sees it" (ticked and locked while Everyone is
selected). The database enforces this, not just the form.

Both sides are notified. When someone asks to join your outing, your phone
gets a notification (Android) and the request is listed at the top of your
inbox, with the bell lit, until you answer. When the host accepts or
declines, the person who asked gets a phone notification and a line in their
inbox ("Alex accepted your request").

**The feed:** every outing is the same white card under the heading; with
a mouse over it a card turns navy, and a filter chip takes its selected
colour (navy for the day chips, its own colour for a category, whose dot
goes away while it does). The time chips are Today, Tomorrow, This weekend
and Past. Past shows the outings that are over and have left the feed, back
to 30 days ago, under a heading for each day with the most recent first.
"Friends going" is a chip on Explore only. On a phone, where a row of
chips is longer than the screen, small arrows at its ends slide it along. An outing that has started sits
at the end under "Already started", after everything still to come.
Profiles do the same with their Hosted and Joined lists: what is coming up
first, then "Already happened". A card whose outing is over is dimmed by a
dark scrim and reads "Ended". On the map, pins are gold and turn navy when
picked or under the mouse.

**When an outing is:** a start date and time, and optionally an end: an end
time ("7:00 – 9:00 PM"), a last day for a range of dates (a trip from Friday
to Sunday), or both. The date and time pop-ups are the app's own
(`lib/widgets/pickers.dart`); in the calendar, "Several days" lets you tap a
first and a last day, and in the time pop-up the hour and minutes are typed. An outing stays listed, and can be joined, until 2
hours after it starts or until it ends if that is later. It counts as over
when its end has passed, or, if it gave no end, once it has started. A
repeating outing is one day each time, so it can have an end time but not an
end date.

**Photo and handles:** in Settings (or the camera button on your own
profile) you can add a profile photo, and any of Instagram, LinkedIn,
TikTok, X / Twitter, Threads, Facebook and a free-form "Other". All of it is
optional. Handles are typed as usernames ("@maya.r" and a pasted profile
link both work) and show on your profile as buttons that open that page.
After you choose a picture, a crop pop-up lets you drag and zoom it inside a
square frame; what is uploaded is that square as a JPG of at most 512 px.
Photos are kept in a Supabase Storage bucket where each student can only
write to their own folder.

**The website fits its window**, in steps, each taken only when there is
room (`Wide` in `lib/widgets/wide.dart`):

| Window | What you get |
| --- | --- |
| under 360 px | the phone layout as it is at 360 px, drawn smaller to fit, so nothing is cut short however narrow the window gets |
| 360 to 640 px | the phone layout, filling the window |
| 640 px and up | a strip of icons replaces the bottom tabs (notifications stay a bell on the feed, as on a phone); lists become grids |
| about 840 px | pages split into two columns |
| about 940 px | the feed shows the map beside the list (a card under the mouse lights up its pin; clicking a pin lights up its card) |
| 1180 px and up | the icon strip becomes the full side menu |

In a short window the menu, the pages and the pop-ups scroll rather than
being cut off. The phone app is unchanged: it keeps the phone layout on any
screen, since these layouts only switch on in a browser.

To see the narrow sizes on a computer, use the browser's device toolbar
(in Chrome: F12, then Ctrl+Shift+M, and drag the page's edge). Dragging the
window itself stops at about 500 px, because Chrome will not make its own
window any narrower; that limit is the browser's, not the site's.
`test/narrow_test.dart` opens every page at widths from 160 to 639 px and
fails if anything does not fit.

**Friends:** the page has two parts, side by side on a laptop and one under
the other on a phone. First: requests waiting for you (with what you have in
common, such as mutual friends or a shared group), your friends (each with
the next outing they are going to, or "No plans yet"), and the requests you
sent, folded away until tapped. Second: "People you may know", up to three
students who share a group or an upcoming outing with you; and under it
"Your friends are going to…", up to three upcoming outings a friend is going
to and you aren't, each with a button to tag along (it reads "Ask to join"
where the host approves people first). Accept, Decline, Add and Tag along show their
result at once and are put back, with the reason, if the server says no.
Profiles don't record where someone lives, so "on your floor" is a shared
group like any other.

**Distances:** "Nearest first" asks for your location the first time you tap
it (the phone's, or the browser's on the web). Until you allow it, and
whenever it isn't available, distances are measured from Sproul Plaza.

**Alerts:** when you share an outing with friends or a group, each person
gets one notification. It appears in their inbox (the bell on the feed, at
`/notifications`) within moments, with a gold dot until they open it. So does
a cancellation of an outing they joined. This works everywhere, including the
website. A notification on the phone's home screen is extra, and Android
only; see below.

Not there yet:

- **Texts and calls:** need Twilio secrets (see `supabase/README.md`).
  Without them the app texts in free mode: after you post, your outing's
  page offers "Open Messages", which opens your phone's Messages app with
  the invitation and the numbers of the people who chose texts, for you to
  send. That only has anyone to text once people can confirm a phone number,
  which needs the Twilio Verify secrets (next point), so it has not been
  seen working end to end.
- **Phone notifications** work on Android only, and only after the Firebase
  setup below. iPhone needs a Mac and Apple's developer program. On the web,
  alerts are seen in the inbox.
- **Phone confirmation** answers "isn't set up yet" until the Twilio Verify
  secrets are set, so everyone stays on app notifications.
- **Place search** asks the `places-search` function for real places, but
  that needs a Google Places key: set the secret `GOOGLE_PLACES_API_KEY`
  (see `supabase/README.md`). Until then the "Where" field suggests from the
  built-in list in `lib/data/places.dart`, and always accepts free text.
- **Sign-in on phones** opens Google in the browser and returns through
  `edu.berkeley.tagalong://login-callback` (works on the Android emulator).
  The native Google account picker from the PRD is not built.
- **Not built:** chat inside an outing and suggesting a category from the
  text (both stretch goals in the PRD).

## Phone notifications (Android)

The app and the server are ready for these; what's missing is a Firebase
project, which only you can create. Until then the app runs normally and
alerts are seen in the inbox.

1. **Create a Firebase project** at console.firebase.google.com (Google
   Analytics isn't needed).
2. **Add an Android app** to it with the package name
   `edu.berkeley.tagalong.tagalong_app`. Download the `google-services.json`
   it offers and save it as `android/app/google-services.json`. Skip the
   console's "add the SDK" steps; that part is already done. The file is in
   `.gitignore`.
3. **Let the server send messages.** In the Firebase console, open Project
   settings → Service accounts → Generate new private key. That downloads a
   JSON file; keep it out of this folder, it is a secret. In the Supabase
   dashboard, open Edge Functions → Secrets, add a secret named
   `FCM_SERVICE_ACCOUNT`, and paste the whole contents of that file as its
   value.
4. **Run the app on Android**, on a phone or an emulator that has Google
   Play: pick the device in VS Code and press F5 with the "TagAlong"
   configuration. Sign in, and allow notifications when asked.
5. **Try it.** Have someone else share an outing with a group you are both
   in (the host is never notified of their own outing). With the app in the
   background, the notification appears on the phone; tapping it opens the
   outing. With the app open, the bell on the feed lights up instead.

How it works: `lib/services/push.dart` registers the phone with Firebase and
saves its address on your account; the `notify-outing` function sends to that
address when an outing is shared with you.

## Deploy the web build

The live site is https://tagalong-drab.vercel.app. To update it:

```
python tool/deploy_web.py --prod
```

That builds the site with `env.json` and uploads the finished files (Vercel
can't build Flutter itself). Without `--prod` it makes a preview deployment
with its own address. It needs `vercel login` once. Every path is served by
the app, so links like `/join/K7PQ2X` open correctly.

Google sign-in only returns to addresses listed in Supabase under
Authentication → URL Configuration, so the live address has to be there
(`https://tagalong-drab.vercel.app/**`), and it should be the Site URL.

To try a built site locally first: `flutter build web
--dart-define-from-file=env.json`, then `python tool/serve_web.py`
(port 8123).
