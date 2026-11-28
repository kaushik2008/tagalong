// The rules as demo mode applies them (no server). The database applies the
// same rules for real; those are tested in supabase/tests/rules_test.sql.
import 'dart:convert';
import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:tagalong_app/data/repo.dart';
import 'package:tagalong_app/data/seed.dart';
import 'package:tagalong_app/models/app_notification.dart';
import 'package:tagalong_app/models/category.dart';
import 'package:tagalong_app/models/outing.dart';
import 'package:tagalong_app/models/person.dart';
import 'package:tagalong_app/models/social.dart';
import 'package:tagalong_app/services/location.dart';
import 'package:tagalong_app/util/format.dart';
import 'package:tagalong_app/util/photo.dart';

import 'fake_backend.dart' show tinyPng;

/// A Wednesday at noon, so "tonight", "tomorrow" and "this weekend" are all
/// still ahead.
final _noon = DateTime(2026, 11, 18, 12);

Repo _repo() => Repo(clock: () => _noon)..signInAsDemoUser();

OutingDraft _draft({DateTime? at}) => OutingDraft()
  ..what = 'Test outing'
  ..category = Category.food
  ..placeName = 'Sproul Plaza'
  ..startsAt = at ?? _noon.add(const Duration(hours: 3));

final _refused = throwsA(isA<RuleError>());

void main() {
  group('sign-in', () {
    test('only @berkeley.edu accounts get in', () {
      final repo = Repo(clock: () => _noon);
      expect(() => repo.signIn('someone@gmail.com'), _refused);
      expect(repo.signedIn, isFalse);

      repo.signIn('new.student@berkeley.edu');
      expect(repo.signedIn, isTrue);
      expect(repo.me.name, 'New Student');
      expect(repo.onboarded, isFalse);
    });
  });

  group('visibility', () {
    test('friends-only outings are hidden from non-friends', () async {
      final repo = _repo();
      final outing = await repo.createOuting(_draft()
        ..isPublic = false
        ..shareWithFriends = true);

      repo.signIn('jordan@berkeley.edu'); // a friend
      expect(repo.canSee(outing), isTrue);

      repo.signIn('maya@berkeley.edu'); // not a friend
      expect(repo.canSee(outing), isFalse);
      expect(repo.feed(tab: FeedTab.friendsAndGroups), isNot(contains(outing)));
    });

    test('specific-friend outings reach only those friends', () async {
      final repo = _repo();
      final outing = await repo.createOuting(_draft()
        ..isPublic = false
        ..specificFriendIds = {'jordan'});

      repo.signIn('jordan@berkeley.edu');
      expect(repo.canSee(outing), isTrue);

      repo.signIn('priya@berkeley.edu'); // also a friend, but not picked
      expect(repo.canSee(outing), isFalse);
    });

    test('group outings are visible to members only', () async {
      final repo = _repo();
      final outing = await repo.createOuting(_draft()
        ..isPublic = false
        ..groupIds = {'cs61a'});

      repo.signIn('dev@berkeley.edu'); // in CS 61A study crew
      expect(repo.canSee(outing), isTrue);

      repo.signIn('maya@berkeley.edu'); // not in it
      expect(repo.canSee(outing), isFalse);
    });

    test('recipients are counted once and never include the host', () async {
      final repo = _repo();
      final outing = await repo.createOuting(_draft()
        ..isPublic = false
        ..shareWithFriends = true
        ..groupIds = {'unit2'});
      final recipients = repo.recipientsOf(outing);

      expect(recipients, isNot(contains(demoUserId)));
      // 6 friends + 8 other group members, with Jordan, Priya and Zoe in both.
      expect(recipients.length, 11);
    });
  });

  group('joining', () {
    test('a hard limit blocks joins once the outing is full', () async {
      final repo = _repo();
      // Shared with friends, where joining is instant. (Open to everyone,
      // people would ask first: see the tests below.)
      final outing = await repo.createOuting(_draft()
        ..isPublic = false
        ..shareWithFriends = true
        ..expectedSize = 2
        ..hardLimit = true);

      repo.signIn('jordan@berkeley.edu');
      await repo.joinOuting(outing.id);
      expect(outing.spotsLeft, 0);

      // Priya is a friend too, so it is only the limit that stops her.
      repo.signIn('priya@berkeley.edu');
      await expectLater(
          repo.joinOuting(outing.id),
          throwsA(isA<RuleError>()
              .having((e) => e.message, 'message', 'This outing is full.')));
      expect(outing.memberIds, [demoUserId, 'jordan']);
    });

    test('the host is first in the list and cannot leave', () async {
      final repo = _repo();
      final outing = await repo.createOuting(_draft());
      expect(outing.memberIds.first, demoUserId);
      await expectLater(repo.leaveOuting(outing.id), _refused);
    });

    test('with "approve requests" on, joining asks the host first', () async {
      final repo = _repo();
      final outing = await repo.createOuting(_draft()
        ..expectedSize = 2
        ..hardLimit = true
        ..requiresApproval = true);
      List<String> waiting() => [
            for (final r in repo.joinRequestsForMe)
              if (r.outing.id == outing.id) r.userId,
          ];

      // Two people ask. Neither is going yet, so nobody is turned away for
      // lack of room.
      repo.signIn('jordan@berkeley.edu');
      await repo.joinOuting(outing.id);
      repo.signIn('maya@berkeley.edu');
      await repo.joinOuting(outing.id);
      expect(outing.memberIds, [demoUserId]);
      expect(outing.requestedIds, ['jordan', 'maya']);
      // Only the host can answer.
      await expectLater(
          repo.respondJoinRequest(outing.id, 'jordan', accept: true), _refused);

      repo.signInAsDemoUser();
      expect(waiting(), ['jordan', 'maya']);

      await repo.respondJoinRequest(outing.id, 'jordan', accept: true);
      expect(outing.memberIds, [demoUserId, 'jordan']);
      // That filled it, so the other request can only be declined.
      await expectLater(
          repo.respondJoinRequest(outing.id, 'maya', accept: true), _refused);
      await repo.respondJoinRequest(outing.id, 'maya', accept: false);
      expect(outing.memberIds, [demoUserId, 'jordan']);
      expect(outing.requestedIds, isEmpty);
      expect(waiting(), isEmpty);
    });

    test('open to everyone always asks first; with friends it is a choice',
        () async {
      final repo = _repo();
      // The host left the box unticked both times.
      final open = await repo.createOuting(_draft());
      final friends = await repo.createOuting(_draft()
        ..isPublic = false
        ..shareWithFriends = true);
      expect(open.requiresApproval, isTrue);
      expect(friends.requiresApproval, isFalse);

      repo.signIn('jordan@berkeley.edu');
      await repo.joinOuting(open.id);
      await repo.joinOuting(friends.id);
      expect(open.requestedIds, ['jordan']);
      expect(open.memberIds, [demoUserId]);
      expect(friends.memberIds, [demoUserId, 'jordan']);

      // Opening the friends outing to everyone switches approval on; taking
      // it back to friends hands the choice back to the host.
      repo.signInAsDemoUser();
      await repo.updateOuting(friends.id, OutingDraft.from(friends)
        ..isPublic = true
        ..shareWithFriends = false);
      expect(friends.requiresApproval, isTrue);
      await repo.updateOuting(friends.id, OutingDraft.from(friends)
        ..isPublic = false
        ..shareWithFriends = true
        ..requiresApproval = false);
      expect(friends.requiresApproval, isFalse);
    });

    test('the host hears about a request, and the asker hears the answer',
        () async {
      final repo = _repo();
      final outing = await repo.createOuting(_draft());

      repo.signIn('jordan@berkeley.edu');
      await repo.joinOuting(outing.id);
      repo.signIn('maya@berkeley.edu');
      await repo.joinOuting(outing.id);

      repo.signInAsDemoUser();
      await repo.respondJoinRequest(outing.id, 'jordan', accept: true);
      await repo.respondJoinRequest(outing.id, 'maya', accept: false);

      NotificationKind? heard() => repo.notifications
          .where((n) => n.outingId == outing.id)
          .map((n) => n.kind)
          .singleOrNull;
      repo.signIn('jordan@berkeley.edu');
      expect(heard(), NotificationKind.requestAccepted);
      final answer =
          repo.notifications.firstWhere((n) => n.outingId == outing.id);
      expect(answer.unread, isTrue);
      expect(answer.actorId, demoUserId);
      repo.signIn('maya@berkeley.edu');
      expect(heard(), NotificationKind.requestDeclined);

      // Maya asks again and is declined again: still one notice, new again.
      await repo.markNotificationsRead();
      await repo.joinOuting(outing.id);
      repo.signInAsDemoUser();
      await repo.respondJoinRequest(outing.id, 'maya', accept: false);
      repo.signIn('maya@berkeley.edu');
      expect(heard(), NotificationKind.requestDeclined);
      expect(repo.unreadNotificationCount, 1);
    });

    test('a request to join can be taken back', () async {
      final repo = _repo();
      final outing = await repo.createOuting(_draft()..requiresApproval = true);

      repo.signIn('jordan@berkeley.edu');
      await repo.joinOuting(outing.id);
      expect(outing.requestedIds, ['jordan']);
      await repo.leaveOuting(outing.id);
      expect(outing.requestedIds, isEmpty);
      expect(outing.memberIds, [demoUserId]);
    });
  });

  group('repeating outings', () {
    test('create one outing per matching date for 4 weeks', () async {
      final repo = _repo();
      final first = await repo.createOuting(_draft()..repeatDays = {1, 3, 5});
      final series =
          repo.outings.where((o) => o.seriesId == first.seriesId).toList();

      expect(series.length, 12); // Mon, Wed, Fri x 4 weeks
      expect(series.every((o) => {1, 3, 5}.contains(o.startsAt.weekday)), isTrue);

      // Joining one date doesn't sign you up for the rest.
      repo.signIn('jordan@berkeley.edu');
      await repo.joinOuting(series[0].id);
      expect(series[1].memberIds, isNot(contains('jordan')));
    });

    test('cancelling the series removes every upcoming date', () async {
      final repo = _repo();
      final first = await repo.createOuting(_draft()..repeatDays = {2});
      await repo.cancelOuting(first.id, wholeSeries: true);
      expect(
        repo.outings.where((o) => o.seriesId == first.seriesId && !o.cancelled),
        isEmpty,
      );
    });
  });

  group('feed', () {
    test('outings must be in the future when posted', () async {
      final repo = _repo();
      await expectLater(
        repo.createOuting(
            _draft(at: _noon.subtract(const Duration(minutes: 1)))),
        _refused,
      );
    });

    test('filters combine: Today + Food', () {
      final repo = _repo();
      final result = repo.feed(
        time: TimeFilter.today,
        categories: {Category.food},
      );
      expect(result, isNotEmpty);
      for (final o in result) {
        expect(o.category, Category.food);
        expect(o.startsAt.day, _noon.day);
      }
    });

    test('outings drop out 2 hours after they start', () async {
      var now = _noon;
      final repo = Repo(clock: () => now)..signInAsDemoUser();
      final outing = await repo
          .createOuting(_draft(at: _noon.add(const Duration(hours: 1))));

      now = _noon.add(const Duration(hours: 2, minutes: 59));
      expect(repo.feed(), contains(outing));
      now = _noon.add(const Duration(hours: 3, minutes: 1));
      expect(repo.feed(), isNot(contains(outing)));
    });

    test('what has already started goes after everything still to come',
        () async {
      var now = _noon;
      final repo = Repo(clock: () => now)..signInAsDemoUser();
      final soon = await repo
          .createOuting(_draft(at: _noon.add(const Duration(minutes: 30))));
      expect(repo.hasStarted(soon), isFalse);

      // 45 minutes on it has started. It stays listed, but below the rest,
      // whichever way the feed is sorted.
      now = _noon.add(const Duration(minutes: 45));
      expect(repo.hasStarted(soon), isTrue);
      for (final sort in FeedSort.values) {
        final feed = repo.feed(sort: sort);
        expect(feed, contains(soon));
        final firstStarted = feed.indexWhere(repo.hasStarted);
        expect(firstStarted, greaterThan(0), reason: 'others are still ahead');
        expect(feed.skip(firstStarted).every(repo.hasStarted), isTrue,
            reason: 'nothing still to come sits below a started one ($sort)');
      }
      // "Today" covers it too: what just started and the rest of the day.
      expect(repo.feed(time: TimeFilter.today), contains(soon));
    });
  });

  group('an optional end', () {
    final start = _noon.add(const Duration(hours: 3)); // Wednesday, 3 PM

    test('an end time, a range of dates, or neither', () async {
      final repo = _repo();

      final plain = await repo.createOuting(_draft(at: start));
      expect(plain.endsAt, isNull);
      expect(outingWhen(plain, _noon), 'Today · 3:00 PM');

      final evening = await repo.createOuting(
          _draft(at: start)..endsAt = start.add(const Duration(hours: 2)));
      expect(evening.isMultiDay, isFalse);
      expect(outingWhen(evening, _noon), 'Today · 3:00 – 5:00 PM');

      // Through Friday, with no end time.
      final trip = await repo.createOuting(_draft(at: start)
        ..endsAt = DateTime(2026, 11, 20, 23, 59)
        ..hasEndTime = false);
      expect(trip.isMultiDay, isTrue);
      expect(outingWhen(trip, _noon), 'Today – Fri · 3:00 PM');
      expect(outingWhenLong(trip, _noon),
          'Today, Nov 18 · 3:00 PM to Fri, Nov 20');

      // Through Friday at 5.
      final timed = await repo.createOuting(
          _draft(at: start)..endsAt = DateTime(2026, 11, 20, 17));
      expect(outingWhenLong(timed, _noon),
          'Today, Nov 18 · 3:00 PM to Fri, Nov 20 · 5:00 PM');

      // Late into the night is still one evening, not a range of dates.
      final late = await repo.createOuting(_draft(at: DateTime(2026, 11, 18, 22))
        ..endsAt = DateTime(2026, 11, 19, 1));
      expect(late.isMultiDay, isFalse);
      expect(outingWhen(late, _noon), 'Tonight · 10:00 PM – 1:00 AM');
    });

    test('the end has to make sense', () async {
      final repo = _repo();
      await expectLater(
          repo.createOuting(_draft(at: start)..endsAt = start), _refused);
      await expectLater(
        repo.createOuting(
            _draft(at: start)..endsAt = start.add(const Duration(days: 40))),
        _refused,
      );
      // A repeating outing is one day each time.
      await expectLater(
        repo.createOuting(_draft(at: start)
          ..repeatDays = {1, 3}
          ..endsAt = start.add(const Duration(days: 2))),
        _refused,
      );
    });

    test('it is listed until it ends, and only then is it over', () async {
      var now = _noon;
      final repo = Repo(clock: () => now)..signInAsDemoUser();
      final short = await repo.createOuting(_draft(at: start));
      final long = await repo.createOuting(
          _draft(at: start)..endsAt = start.add(const Duration(hours: 6)));

      // Three hours in: the one with no end has dropped out (2 hours after
      // it started); the other is still going on.
      now = start.add(const Duration(hours: 3));
      expect(repo.feed(), isNot(contains(short)));
      expect(repo.isOver(short), isTrue);
      expect(repo.feed(), contains(long));
      expect(repo.hasStarted(long), isTrue);
      expect(repo.isOver(long), isFalse);

      now = start.add(const Duration(hours: 7));
      expect(repo.isOver(long), isTrue);
      expect(repo.feed(), isNot(contains(long)));
    });

    test('a trip that began yesterday still counts as today', () async {
      var now = _noon;
      final repo = Repo(clock: () => now)..signInAsDemoUser();
      final trip = await repo.createOuting(
          _draft(at: start)..endsAt = start.add(const Duration(days: 3)));

      now = _noon.add(const Duration(days: 1));
      expect(repo.feed(time: TimeFilter.today), contains(trip));
      expect(repo.feed(time: TimeFilter.tomorrow), contains(trip));
      // And it sits after what is still to come.
      expect(repo.feed().last, trip);
    });

    test('every date of a repeating outing is as long as the first', () async {
      final repo = _repo();
      final first = await repo.createOuting(_draft(at: start)
        ..repeatDays = {1, 2, 3, 4, 5, 6, 7}
        ..endsAt = start.add(const Duration(minutes: 90)));
      final series =
          repo.outings.where((o) => o.seriesId == first.seriesId).toList();
      expect(series.length, 28);
      for (final o in series) {
        expect(o.endsAt!.difference(o.startsAt), const Duration(minutes: 90));
      }

      // Editing the series gives every date the new length.
      await repo.updateOuting(
        first.id,
        OutingDraft.from(first)..endsAt = start.add(const Duration(hours: 2)),
        wholeSeries: true,
      );
      for (final o in series) {
        expect(o.endsAt!.difference(o.startsAt), const Duration(hours: 2));
      }
    });
  });

  group('profile', () {
    test('lists what is coming up before what is already over', () async {
      var now = _noon;
      final repo = Repo(clock: () => now)..signInAsDemoUser();
      final first = await repo
          .createOuting(_draft(at: _noon.add(const Duration(hours: 1))));
      final second = await repo
          .createOuting(_draft(at: _noon.add(const Duration(hours: 5))));

      // Next morning both are over. They stay on the profile, under
      // everything still to come, the latest one first.
      now = _noon.add(const Duration(hours: 20));
      final hosted = repo.hostedBy(repo.meId);
      final firstOver = hosted.indexWhere(repo.hasStarted);
      expect(firstOver, greaterThan(0), reason: 'the demo host has more ahead');
      expect(hosted.skip(firstOver).every(repo.hasStarted), isTrue);
      expect(hosted.indexOf(second), lessThan(hosted.indexOf(first)));
    });

    Future<void> save(Repo repo, {Map<SocialNetwork, String>? socials}) =>
        repo.updateProfile(
          name: 'Kaushik C.',
          year: '1st year',
          major: 'Computer Science',
          socials: socials,
        );

    test('social handles are optional, and kept as bare usernames', () async {
      final repo = _repo();
      expect(repo.me.socials, isEmpty);

      await save(repo, socials: {
        SocialNetwork.instagram: '@kaushik.c',
        SocialNetwork.linkedin: 'https://www.linkedin.com/in/kaushik-c-123/',
        SocialNetwork.tiktok: '   ', // left blank: not on the profile
        SocialNetwork.other: 'kaushik.dev',
      });
      expect(repo.me.socials, {
        SocialNetwork.instagram: 'kaushik.c',
        SocialNetwork.linkedin: 'kaushik-c-123',
        SocialNetwork.other: 'kaushik.dev',
      });

      // Saving name, year and major alone leaves them as they are.
      await save(repo);
      expect(repo.me.socials, hasLength(3));

      // And they can all be taken away again.
      await save(repo, socials: {});
      expect(repo.me.socials, isEmpty);
    });

    test('something that cannot be a handle is refused, and says which',
        () async {
      final repo = _repo();
      await expectLater(
        save(repo, socials: {SocialNetwork.x: 'not a handle!'}),
        throwsA(isA<RuleError>()
            .having((e) => e.message, 'message', contains('X / Twitter'))),
      );
      await expectLater(
        save(repo, socials: {SocialNetwork.other: 'x' * 101}),
        _refused,
      );
      expect(repo.me.socials, isEmpty);
    });

    test('each handle opens its own site', () {
      String? link(SocialNetwork n, String value) =>
          n.linkFor(value)?.toString();
      expect(link(SocialNetwork.instagram, 'maya.r'),
          'https://www.instagram.com/maya.r/');
      expect(link(SocialNetwork.linkedin, 'maya-r'),
          'https://www.linkedin.com/in/maya-r/');
      expect(link(SocialNetwork.tiktok, 'maya.r'),
          'https://www.tiktok.com/@maya.r');
      expect(link(SocialNetwork.x, 'maya_r'), 'https://x.com/maya_r');
      expect(link(SocialNetwork.threads, 'maya.r'),
          'https://www.threads.com/@maya.r');
      expect(link(SocialNetwork.facebook, 'maya.r'),
          'https://www.facebook.com/maya.r');
      // "Other" is a link only when it is a web address.
      expect(link(SocialNetwork.other, 'maya.dev'), 'https://maya.dev');
      expect(link(SocialNetwork.other, 'https://maya.dev/about'),
          'https://maya.dev/about');
      expect(link(SocialNetwork.other, 'Discord: maya#1234'), isNull);
      // A handle can't smuggle in another site.
      expect(SocialNetwork.instagram.valueFrom('evil.example/maya?x=1'),
          'maya');
      expect(SocialNetwork.instagram.valueFrom('maya r'), isNull);
    });

    test('a profile photo is a small JPG, PNG or WebP, and can be removed',
        () async {
      final repo = _repo();
      expect(repo.hasPhoto, isFalse);

      // Not a picture, whatever the file was called.
      await expectLater(
          repo.setPhoto(Uint8List.fromList(utf8.encode('<svg></svg>'))),
          _refused);
      // A JPG, but over 2 MB.
      final huge = Uint8List(maxPhotoBytes + 1)..setAll(0, [0xFF, 0xD8, 0xFF]);
      await expectLater(repo.setPhoto(huge), _refused);
      expect(repo.hasPhoto, isFalse);

      await repo.setPhoto(tinyPng);
      expect(repo.hasPhoto, isTrue);
      await repo.removePhoto();
      expect(repo.hasPhoto, isFalse);
    });
  });

  group('notifications', () {
    test('sharing an outing invites each person once, never the host',
        () async {
      final repo = _repo();
      final before = repo.notifications.length;
      final outing = await repo.createOuting(_draft()
        ..isPublic = false
        ..shareWithFriends = true
        ..groupIds = {'unit2'});
      expect(repo.notifications.length, before, reason: 'not the host');

      repo.signIn('jordan@berkeley.edu'); // a friend and in the group
      final mine =
          repo.notifications.where((n) => n.outingId == outing.id).toList();
      expect(mine.length, 1);
      expect(mine.single.kind, NotificationKind.invite);
      expect(mine.single.unread, isTrue);

      await repo.markNotificationsRead();
      expect(repo.unreadNotificationCount, 0);
    });

    test('public outings invite no one', () async {
      final repo = _repo();
      final outing = await repo.createOuting(_draft());
      repo.signIn('jordan@berkeley.edu');
      expect(repo.notifications.where((n) => n.outingId == outing.id), isEmpty);
    });

    test('a repeating outing invites for its first date only', () async {
      final repo = _repo();
      final first = await repo.createOuting(_draft()
        ..isPublic = false
        ..shareWithFriends = true
        ..repeatDays = {1, 3, 5});
      repo.signIn('jordan@berkeley.edu');
      final seriesIds = {
        for (final o in repo.outings)
          if (o.seriesId == first.seriesId) o.id,
      };
      final invites =
          repo.notifications.where((n) => seriesIds.contains(n.outingId));
      expect(invites.map((n) => n.outingId), [first.id]);
    });

    test('cancelling tells everyone who joined', () async {
      final repo = _repo();
      final outing = await repo.createOuting(_draft());
      repo.signIn('maya@berkeley.edu');
      await repo.joinOuting(outing.id);
      repo.signInAsDemoUser();
      await repo.cancelOuting(outing.id);

      repo.signIn('maya@berkeley.edu');
      final mine =
          repo.notifications.where((n) => n.outingId == outing.id).toList();
      expect(mine.single.kind, NotificationKind.cancelled);
    });

    test('the demo student starts with invitations waiting', () {
      final repo = _repo();
      expect(repo.unreadNotificationCount, greaterThan(0));
    });
  });

  group('location', () {
    test('distances are from Sproul Plaza until location is allowed', () async {
      // The phone says no at first, then answers with downtown Oakland.
      var allowed = false;
      final repo = Repo(
        clock: () => _noon,
        location: LocationService(
          find: ({required bool ask}) async =>
              allowed && ask ? const GeoPoint(37.8044, -122.2712) : null,
        ),
      )..signInAsDemoUser();
      final outing = repo.outings.firstWhere((o) => o.what == 'Dinner at Crossroads');
      final fromCampus = repo.milesTo(outing);
      expect(fromCampus, lessThan(1));

      expect(await repo.useMyLocation(ask: true), isFalse);
      expect(repo.location.isReal, isFalse);
      expect(repo.milesTo(outing), fromCampus);

      allowed = true;
      // Without asking, nothing is looked up.
      expect(await repo.useMyLocation(ask: false), isFalse);

      var redrawn = 0;
      repo.addListener(() => redrawn++);
      expect(await repo.useMyLocation(ask: true), isTrue);
      expect(repo.location.isReal, isTrue);
      expect(repo.milesTo(outing), greaterThan(3));
      expect(redrawn, 1, reason: 'cards show the new distances');
    });
  });

  group('the Past chip', () {
    test('holds what has left the feed, the most recent first', () async {
      var now = _noon;
      final repo = Repo(clock: () => now)..signInAsDemoUser();
      final past = repo.feed(time: TimeFilter.past);
      expect(past.map((o) => o.what), [
        'Intramural soccer at Underhill', // yesterday
        'Dumpling night at Great China', // 3 days ago
        'Haas career fair walkthrough', // 6 days ago
      ]);
      // None of them is in the feed itself, and nothing in the feed is past.
      expect(repo.feed().toSet().intersection(past.toSet()), isEmpty);

      // An outing moves over once it has left the feed, 2 hours after it
      // starts (or when it ends, if that is later).
      final lunch = await repo
          .createOuting(_draft(at: _noon.add(const Duration(hours: 1))));
      now = _noon.add(const Duration(hours: 2));
      expect(repo.feed(), contains(lunch));
      expect(repo.feed(time: TimeFilter.past), isNot(contains(lunch)));
      now = _noon.add(const Duration(hours: 4));
      expect(repo.feed(), isNot(contains(lunch)));
      final later = repo.feed(time: TimeFilter.past);
      expect(later, contains(lunch));
      final starts = [for (final o in later) o.startsAt];
      expect(starts, [...starts]..sort((a, b) => b.compareTo(a)),
          reason: 'latest first');
      expect(later.first.startsAt, lunch.startsAt,
          reason: 'outings from today sit above the older ones');

      // The category chips and the tab still narrow it.
      expect(
        repo
            .feed(time: TimeFilter.past, categories: {Category.events})
            .map((o) => o.what),
        ['Haas career fair walkthrough'],
      );
      expect(
          repo.feed(tab: FeedTab.friendsAndGroups, time: TimeFilter.past),
          isEmpty);
    });

    test('a cancelled outing is not under Past', () async {
      var now = _noon;
      final repo = Repo(clock: () => now)..signInAsDemoUser();
      final outing = await repo
          .createOuting(_draft(at: _noon.add(const Duration(hours: 1))));
      await repo.cancelOuting(outing.id);
      now = _noon.add(const Duration(days: 1));
      expect(repo.feed(time: TimeFilter.past), isNot(contains(outing)));
    });
  });

  group('time chips', () {
    test('each means a window of time', () {
      final wednesday = DateTime(2026, 11, 18, 12);
      // Today: until midnight, with no lower edge, so what started within
      // the last 2 hours is still in.
      expect(timeWindow(TimeFilter.today, wednesday),
          (from: null, to: DateTime(2026, 11, 19)));
      expect(timeWindow(TimeFilter.tomorrow, wednesday),
          (from: DateTime(2026, 11, 19), to: DateTime(2026, 11, 20)));
      // Saturday the 21st through Sunday the 22nd.
      expect(timeWindow(TimeFilter.weekend, wednesday),
          (from: DateTime(2026, 11, 21), to: DateTime(2026, 11, 23)));
    });

    test('on a weekend, "this weekend" is what is left of it', () {
      final saturday = DateTime(2026, 11, 21, 9);
      final sunday = DateTime(2026, 11, 22, 9);
      expect(timeWindow(TimeFilter.weekend, saturday),
          (from: DateTime(2026, 11, 21), to: DateTime(2026, 11, 23)));
      expect(timeWindow(TimeFilter.weekend, sunday),
          (from: DateTime(2026, 11, 22), to: DateTime(2026, 11, 23)));
    });
  });

  group('groups', () {
    test('join by code, and only admins can reset it', () async {
      final repo = _repo();
      final group = await repo.joinGroup('show26');
      expect(group.name, 'Showcase');
      expect(group.hasMember(demoUserId), isTrue);
      await expectLater(repo.resetInviteCode(group.id), _refused);
      await expectLater(repo.joinGroup('NOPE00'), _refused);
    });
  });

  group('the Friends page', () {
    test('lists the next outings a friend is going to and you are not',
        () async {
      final repo = _repo();
      final list = repo.friendsOutings;
      expect(list, hasLength(3), reason: 'at most three');
      for (final item in list) {
        final o = item.outing;
        expect(o.startsAt.isAfter(_noon), isTrue);
        expect(o.memberIds, isNot(contains(repo.meId)));
        expect(item.friends, isNotEmpty);
        expect(item.friends.every((p) => repo.areFriends(repo.meId, p.id)),
            isTrue);
        expect(o.isFull, isFalse, reason: 'nothing to tap on a full one');
      }
      final times = [for (final item in list) item.outing.startsAt];
      expect(times, [...times]..sort(), reason: 'soonest first');

      // Tagging along takes it off the list, and the next one moves up.
      final first = list.first.outing;
      await repo.joinOuting(first.id);
      expect(repo.friendsOutings.map((i) => i.outing), isNot(contains(first)));
      expect(repo.friendsOutings, hasLength(3));
    });

    test('names the friends: one, two, then "+2"', () {
      final outing = _repo().outings.first;
      Person named(String name) => Person(id: name, name: '$name Example');
      String names(List<String> who) =>
          FriendsOuting(outing: outing, friends: who.map(named).toList()).names;
      expect(names(['Maya']), 'Maya');
      expect(names(['Maya', 'Devin']), 'Maya, Devin');
      expect(names(['Maya', 'Devin', 'Sam']), 'Maya +2');
      expect(names(['Maya', 'Devin', 'Sam', 'Zoe']), 'Maya +3');
    });

    test('suggests people by what you share, most first', () async {
      final repo = _repo();
      final suggested = repo.suggestions;
      // Liam is in two of the demo student's groups; Maya is in one and is
      // going to the boba run with them; Aisha is in one.
      expect(suggested.map((s) => s.person.id), ['liam', 'maya', 'aisha']);
      expect(suggested[0].reason, 'In 2 of your groups');
      expect(suggested[1].reason, 'In Unit 2, Floor 4');
      for (final s in suggested) {
        expect(repo.friendStatus(s.person.id), FriendStatus.none,
            reason: 'never a friend or anyone with a request waiting');
      }

      // Sending a request takes them off the list; so does blocking.
      await repo.sendFriendRequest('liam');
      expect(repo.suggestions.map((s) => s.person.id),
          ['maya', 'aisha', 'tessa']);
      await repo.blockUser('maya');
      expect(repo.suggestions.map((s) => s.person.id), ['aisha', 'tessa']);
    });

    test('someone you only share an outing with says which', () async {
      final repo = _repo();
      repo.addPerson(Person(id: 'kim', name: 'Kim Novak'));
      final mine = repo.hostedBy(repo.meId).first;
      mine.memberIds.add('kim');
      final kim =
          repo.suggestions.where((s) => s.person.id == 'kim').firstOrNull;
      // Three people share a group with the demo student, so Kim is fourth
      // and off the list of three, until two of them are added.
      expect(kim, isNull);
      await repo.sendFriendRequest('liam');
      await repo.sendFriendRequest('maya');
      await repo.sendFriendRequest('aisha');
      await repo.sendFriendRequest('tessa');
      expect(repo.suggestions.single.person.id, 'kim');
      expect(repo.suggestions.single.reason, 'Also going to ${mine.what}');
    });

    test('says what a friend is up to, and what a requester has in common',
        () {
      final repo = _repo();
      // Jordan is going to the demo student's boba run tonight.
      expect(repo.friendStatusLine('jordan'), 'Going to Boba run on Telegraph');
      repo.addPerson(Person(id: 'quiet', name: 'Quiet Friend'));
      repo.addFriendship(repo.meId, 'quiet');
      expect(repo.friendStatusLine('quiet'), 'No plans yet');

      // Alex is friends with three of the demo student's friends and in
      // two of their groups.
      expect(repo.requestContext('alex'),
          '3 mutual friends · Unit 2, Floor 4');
      // Nothing in common: who they are instead.
      repo.addPerson(Person(
          id: 'new', name: 'New Person', year: '1st year', major: 'Math'));
      expect(repo.requestContext('new'), '1st year · Math');
    });
  });

  group('friends', () {
    test('blocking removes the friendship and hides their outings', () async {
      final repo = _repo();
      expect(repo.friendStatus('jordan'), FriendStatus.friends);
      await repo.blockUser('jordan');
      expect(repo.friendStatus('jordan'), FriendStatus.none);
      expect(repo.feed().where((o) => o.hostId == 'jordan'), isEmpty);
    });
  });
}
