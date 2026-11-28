// The app running against a server. A fake stands in for Supabase and
// serves rows captured from the real database schema (see fake_backend.dart),
// so this checks the loading code and how the Repo keeps its copy in step.
import 'dart:async';
import 'dart:typed_data';

import 'package:flutter/foundation.dart' show TargetPlatform;
import 'package:flutter_test/flutter_test.dart';
import 'package:tagalong_app/data/backend.dart';
import 'package:tagalong_app/data/places.dart';
import 'package:tagalong_app/data/repo.dart';
import 'package:tagalong_app/data/snapshot.dart';
import 'package:tagalong_app/models/app_notification.dart';
import 'package:tagalong_app/models/category.dart';
import 'package:tagalong_app/models/outing.dart';
import 'package:tagalong_app/models/social.dart';
import 'package:tagalong_app/services/location.dart';
import 'package:tagalong_app/services/texting.dart';

import 'fake_backend.dart';

Snapshot _snapshot(Map<String, dynamic> rows) => Snapshot.fromRows(
      me: rows['me'] as Map<String, dynamic>,
      profiles: rows['profiles'] as List,
      groups: rows['groups'] as List,
      friendships: rows['friendships'] as List,
      blocks: rows['blocks'] as List,
      outings: rows['outings'] as List,
    );

/// A signed-in Repo on the fake server, plus the fake for inspection.
Future<(Repo, FakeBackend)> _signedIn() async {
  final fake = FakeBackend();
  final repo = Repo(clock: () => fixtureNow, backend: fake);
  addTearDown(repo.dispose);
  fake.userSignsIn();
  await pumpEventQueue();
  return (repo, fake);
}

String _idOf(Repo repo, String name) =>
    repo.people.values.firstWhere((p) => p.name == name).id;

Outing _outingNamed(Repo repo, String what) =>
    repo.outings.firstWhere((o) => o.what == what);

void main() {
  group('reading rows from Supabase', () {
    final s = _snapshot(loadFixture());
    String id(String name) =>
        s.people.values.firstWhere((p) => p.name == name).id;
    Outing outing(String what) => s.outings.firstWhere((o) => o.what == what);

    test('your own profile carries the private fields', () {
      expect(s.me.name, 'Maya Rodriguez');
      expect(s.me.year, '2nd year');
      expect(s.me.email, 'tagalong.demo.maya@berkeley.edu');
      expect(s.notifyChannel, NotifyChannel.app);
      expect(s.phoneVerified, isFalse);
      // Other people come from the profiles view, which has no email.
      expect(s.people[id('Jordan Lee')]!.email, isEmpty);
    });

    test('friends, requests and blocks are sorted out by direction', () {
      expect(s.friendIds, {id('Jordan Lee'), id('Priya Shah')});
      expect(s.incomingRequestIds, {id('Dev Patel')});
      expect(s.sentRequestIds, {id('Elena Park')});
      expect(s.blockedIds, {id('Liam Okafor')});
    });

    test('groups come with their members and admins', () {
      expect(s.groups.length, 2);
      final unit2 = s.groups.values.firstWhere((g) => g.name == 'Unit 2, Floor 4');
      expect(unit2.inviteCode, 'K7PQ2X');
      expect(unit2.memberCount, 7);
      expect(unit2.adminIds, {s.me.id});
    });

    test('outings are parsed, in time order, host first', () {
      expect(s.outings.length, 13);
      final times = [for (final o in s.outings) o.startsAt];
      expect(times, [...times]..sort());

      final ramen = outing('Late-night ramen run');
      expect(ramen.category, Category.food);
      expect(ramen.isPublic, isFalse);
      expect(ramen.groupIds.length, 1);
      expect(ramen.memberIds.first, id('Jordan Lee'));
      expect(ramen.goingCount, 5);
      expect(ramen.estimatedCost, 18);
      expect(ramen.hardLimit, isFalse);

      final target = outing('Target run on Shattuck');
      expect(target.hostId, s.me.id);
      expect(target.estimatedCost, 0); // free
      expect(target.spotsLeft, 2);
      expect(outing('Dinner at Crossroads').estimatedCost, isNull);
    });

    test('an outing says when it ends, if its host did', () {
      final review = outing('CS 61A midterm review');
      expect(review.endsAt!.difference(review.startsAt),
          const Duration(hours: 2));
      expect(review.hasEndTime, isTrue);
      expect(outing('Dinner at Crossroads').endsAt, isNull);
    });

    test('the server already left out what Maya may not see', () {
      // She blocked Liam, so his basketball outing never arrives.
      expect(s.outings.where((o) => o.hostId == id('Liam Okafor')), isEmpty);
    });
  });

  group('signing in', () {
    test('waits to hear about a saved session, then shows sign-in', () async {
      final fake = FakeBackend();
      final repo = Repo(backend: fake);
      addTearDown(repo.dispose);
      expect(repo.restoring, isTrue);
      expect(repo.isDemo, isFalse);
      expect(repo.outings, isEmpty, reason: 'no demo data when connected');

      fake.noSavedSession();
      await pumpEventQueue();
      expect(repo.restoring, isFalse);
      expect(repo.signedIn, isFalse);
    });

    test('loads everything once Google sign-in completes', () async {
      final (repo, fake) = await _signedIn();
      expect(repo.signedIn, isTrue);
      expect(repo.onboarded, isTrue);
      expect(repo.me.name, 'Maya Rodriguez');
      expect(fake.loads, 1);

      // The same person again (a renewed session) doesn't reload.
      fake.userSignsIn();
      await pumpEventQueue();
      expect(fake.loads, 1);
    });

    test('a refused account shows why', () async {
      final fake = FakeBackend();
      final repo = Repo(backend: fake);
      addTearDown(repo.dispose);
      fake.signInIsRefused('Only @berkeley.edu accounts can sign in.');
      await pumpEventQueue();
      expect(repo.signedIn, isFalse);
      expect(repo.restoring, isFalse);
      expect(repo.signInError, 'Only @berkeley.edu accounts can sign in.');
    });

    test('a new student goes through profile setup', () async {
      final fake = FakeBackend();
      (fake.rows['me'] as Map<String, dynamic>)['year'] = null;
      final repo = Repo(clock: () => fixtureNow, backend: fake);
      addTearDown(repo.dispose);
      fake.userSignsIn();
      await pumpEventQueue();
      expect(repo.signedIn, isTrue);
      expect(repo.onboarded, isFalse);

      await repo.completeOnboarding(
          name: 'Maya Rodriguez', year: '1st year', major: 'Data Science');
      expect(fake.calls, contains('updateProfile Maya Rodriguez|1st year|Data Science'));
      expect(repo.onboarded, isTrue);
    });

    test('signing out clears the session', () async {
      final (repo, fake) = await _signedIn();
      await repo.signOut();
      await pumpEventQueue();
      expect(fake.calls, contains('signOut'));
      expect(repo.signedIn, isFalse);
    });
  });

  group('the feed', () {
    test('splits what the server returned into the two tabs', () async {
      final (repo, _) = await _signedIn();
      final explore = repo.feed();
      final mine = repo.feed(tab: FeedTab.friendsAndGroups);

      expect(explore, isNotEmpty);
      expect(explore.every((o) => o.isPublic), isTrue);
      expect(mine.map((o) => o.what),
          containsAll(['Late-night ramen run', 'Gym session at the RSF']));
      expect(mine.every((o) => !o.isPublic), isTrue);
      expect(repo.feed(categories: {Category.trips}).map((o) => o.what),
          ['South Bay trip to Santana Row']);
    });

    test('the database decides what is in the feed, and in what order',
        () async {
      final (repo, fake) = await _signedIn();

      // Asked the moment a screen wants the feed; the local copy fills in
      // until the answer arrives, and both agree.
      final local = repo.feed().map((o) => o.id).toList();
      await pumpEventQueue();
      expect(fake.feedQueries, ['explore|null||false|soonest']);
      expect(repo.feed().map((o) => o.id), local);
      expect(fake.feedQueries.length, 1, reason: 'not asked twice for the same chips');

      // Different chips are a new question, and the server's answer wins
      // even when it disagrees with the local filter.
      final serverSays = [local[3], local[0]];
      fake.feedAnswer = serverSays;
      repo.feed(categories: {Category.food}, sort: FeedSort.nearest);
      await pumpEventQueue();
      expect(fake.feedQueries.last, 'explore|null|food|false|nearest');
      expect(
        repo
            .feed(categories: {Category.food}, sort: FeedSort.nearest)
            .map((o) => o.id),
        serverSays,
      );
    });

    test('an outing that has started is listed after the ones still to come',
        () async {
      final (repo, fake) = await _signedIn();
      final before = repo.feed().map((o) => o.id).toList();
      expect(before.length, greaterThan(2));

      // The first outing in the feed started half an hour ago.
      final row = (fake.rows['outings'] as List)
          .firstWhere((o) => o['id'] == before.first) as Map<String, dynamic>;
      row['starts_at'] = fixtureNow
          .subtract(const Duration(minutes: 30))
          .toUtc()
          .toIso8601String();
      await repo.refresh();

      // The app's own copy says so at once, and the server's answer agrees.
      expect(repo.feed().last.id, before.first);
      await pumpEventQueue();
      expect(repo.feed().last.id, before.first);
      expect(repo.feed().first.id, before[1]);
    });

    test('the Past chip asks the server for what has left the feed',
        () async {
      final (repo, fake) = await _signedIn();
      // Two of Maya's outings are over: one yesterday, one last week.
      DateTime back(int days) => fixtureNow.subtract(Duration(days: days));
      final rows = (fake.rows['outings'] as List).cast<Map<String, dynamic>>();
      final current = repo.feed().map((o) => o.id).toList();
      final lastWeek = rows.firstWhere((o) => o['id'] == current[0]);
      final yesterday = rows.firstWhere((o) => o['id'] == current[1]);
      lastWeek['starts_at'] = back(7).toUtc().toIso8601String();
      yesterday['starts_at'] = back(1).toUtc().toIso8601String();
      lastWeek['ends_at'] = null;
      yesterday['ends_at'] = null;
      await repo.refresh();

      List<String> past() =>
          repo.feed(time: TimeFilter.past).map((o) => o.id).toList();
      // The app's own copy answers at once; the server's answer agrees.
      expect(past(), [current[1], current[0]]);
      await pumpEventQueue();
      expect(fake.feedQueries.last, 'explore|past||false|soonest');
      expect(past(), [current[1], current[0]]);
      // And they are out of the feed itself.
      expect(repo.feed().map((o) => o.id), isNot(contains(current[0])));
    });

    test('the time chip is sent as a window', () async {
      final (repo, fake) = await _signedIn();
      repo.feed(time: TimeFilter.tomorrow);
      await pumpEventQueue();
      expect(fake.feedQueries.last, 'explore|tomorrow||false|soonest');
      final tomorrow = repo.feed(time: TimeFilter.tomorrow);
      expect(tomorrow, isNotEmpty);
      final day = fixtureNow.add(const Duration(days: 1)).day;
      expect(tomorrow.every((o) => o.startsAt.day == day), isTrue);
    });

    test('it is asked again after the data changes', () async {
      final (repo, fake) = await _signedIn();
      repo.feed();
      await pumpEventQueue();
      await repo.joinOuting(_outingNamed(repo, 'Dinner at Crossroads').id);
      repo.feed();
      await pumpEventQueue();
      expect(fake.feedQueries.length, 2);
    });

    test('"nearest" is asked again from a new position', () async {
      final fake = FakeBackend();
      final repo = Repo(
        clock: () => fixtureNow,
        backend: fake,
        location: LocationService(
          find: ({required bool ask}) async =>
              const GeoPoint(37.8044, -122.2712),
        ),
      );
      addTearDown(repo.dispose);
      fake.userSignsIn();
      await pumpEventQueue();

      repo.feed(sort: FeedSort.nearest);
      await pumpEventQueue();
      expect(fake.feedQueries, ['explore|null||false|nearest']);
      expect(fake.feedPositions.last, (37.8696, -122.259));

      expect(await repo.useMyLocation(ask: true), isTrue);
      repo.feed(sort: FeedSort.nearest);
      await pumpEventQueue();
      expect(fake.feedQueries.length, 2);
      expect(fake.feedPositions.last, (37.8044, -122.2712));
    });

    test('if the feed query fails, the local copy is filtered instead',
        () async {
      final (repo, fake) = await _signedIn();
      fake.feedIsDown = true;
      repo.feed();
      await pumpEventQueue();
      final feed = repo.feed();
      expect(feed, isNotEmpty);
      expect(feed.every((o) => o.isPublic), isTrue);
    });

    test('friends going is worked out from your own friendships', () async {
      final (repo, _) = await _signedIn();
      // Jordan hosts it; Priya is going. Both are Maya's friends.
      expect(repo.friendsGoingCount(_outingNamed(repo, 'Late-night ramen run')), 2);
    });
  });

  group('changing things', () {
    test('joining is sent to the server, then the copy is reloaded', () async {
      final (repo, fake) = await _signedIn();
      // A group outing, where joining is instant.
      final gym = _outingNamed(repo, 'Gym session at the RSF');
      expect(gym.isPublic, isFalse);
      expect(gym.requiresApproval, isFalse);
      expect(gym.memberIds, isNot(contains(repo.meId)));

      await repo.joinOuting(gym.id);

      expect(fake.calls, contains('join_outing ${gym.id}'));
      expect(fake.loads, 2);
      expect(repo.outing(gym.id)!.memberIds, contains(repo.meId));

      await repo.leaveOuting(gym.id);
      expect(repo.outing(gym.id)!.memberIds, isNot(contains(repo.meId)));
    });

    test('every outing open to everyone asks the host first', () async {
      final (repo, _) = await _signedIn();
      final open = repo.outings.where((o) => o.isPublic).toList();
      expect(open, isNotEmpty);
      expect(open.every((o) => o.requiresApproval), isTrue,
          reason: 'the database switches it on for public outings');

      final dinner = _outingNamed(repo, 'Dinner at Crossroads');
      await repo.joinOuting(dinner.id);
      expect(repo.outing(dinner.id)!.requestedIds, [repo.meId]);
      expect(repo.outing(dinner.id)!.memberIds, isNot(contains(repo.meId)));
    });

    test('the server\'s refusal reaches the screen as a sentence', () async {
      final (repo, fake) = await _signedIn();
      final dinner = _outingNamed(repo, 'Dinner at Crossroads');
      fake.refuseNextWith = 'This outing is full.';
      await expectLater(
        repo.joinOuting(dinner.id),
        throwsA(isA<RuleError>()
            .having((e) => e.message, 'message', 'This outing is full.')),
      );
      expect(repo.outing(dinner.id)!.memberIds, isNot(contains(repo.meId)));
    });

    test('posting returns the new outing and asks for alerts', () async {
      final (repo, fake) = await _signedIn();
      final unit2 = repo.myGroups.firstWhere((g) => g.name == 'Unit 2, Floor 4');
      final created = await repo.createOuting(OutingDraft()
        ..what = 'Boba run on Telegraph'
        ..category = Category.food
        ..placeName = 'Asha Tea House'
        ..startsAt = fixtureNow.add(const Duration(hours: 3))
        ..isPublic = false
        ..groupIds = {unit2.id});
      await pumpEventQueue();

      expect(created.what, 'Boba run on Telegraph');
      expect(created.memberIds, [repo.meId]);
      expect(repo.feed(tab: FeedTab.friendsAndGroups), contains(created));
      expect(fake.calls, [
        'create_outing Boba run on Telegraph',
        'notify-outing ${created.id}',
      ]);
      // Shared with the 6 other members of the group.
      expect(repo.recipientsOf(created).length, 6);
    });

    test('obvious mistakes are caught before anything is sent', () async {
      final (repo, fake) = await _signedIn();
      await expectLater(
        repo.createOuting(OutingDraft()
          ..what = 'No category'
          ..placeName = 'Somewhere'
          ..startsAt = fixtureNow.add(const Duration(hours: 1))),
        throwsA(isA<RuleError>()),
      );
      expect(fake.calls, isEmpty);
    });

    test('accepting a friend request makes you friends', () async {
      final (repo, _) = await _signedIn();
      final dev = _idOf(repo, 'Dev Patel');
      expect(repo.friendStatus(dev), FriendStatus.incoming);
      expect(repo.friendStatus(_idOf(repo, 'Elena Park')), FriendStatus.requested);

      await repo.respondFriendRequest(dev, accept: true);
      expect(repo.friendStatus(dev), FriendStatus.friends);
    });
  });

  group('the inbox', () {
    test('lists invitations, cancellations and answers to requests', () async {
      final (repo, _) = await _signedIn();
      final inbox = repo.notifications;
      expect(inbox.length, 3);
      expect(repo.unreadNotificationCount, 3);

      // Noah accepted Maya's request to join his pizza outing.
      final accepted =
          inbox.firstWhere((n) => n.kind == NotificationKind.requestAccepted);
      expect(repo.outing(accepted.outingId)!.what, 'Pizza at Cheese Board');
      expect(accepted.actorId, _idOf(repo, 'Noah Chen'));
      expect(repo.outing(accepted.outingId)!.memberIds, contains(repo.meId));

      // Dev asking to join her study session isn't a row in this list: it
      // is under "Waiting for your answer", for as long as he is waiting.
      expect(inbox.where((n) => n.kind == NotificationKind.joinRequest),
          isEmpty);
      final waiting = repo.joinRequestsForMe.single;
      expect(waiting.outing.what, 'Data 8 study session');
      expect(waiting.userId, _idOf(repo, 'Dev Patel'));

      final invite =
          inbox.firstWhere((n) => n.kind == NotificationKind.invite);
      expect(repo.outing(invite.outingId)!.what, 'Late-night ramen run');
      final cancelled =
          inbox.firstWhere((n) => n.kind == NotificationKind.cancelled);
      // A cancelled outing is still loaded for the people who had joined.
      expect(repo.outing(cancelled.outingId)!.what, 'Thrifting on Telegraph');
      expect(repo.outing(cancelled.outingId)!.cancelled, isTrue);
    });

    test('opening it marks everything read', () async {
      final (repo, fake) = await _signedIn();
      await repo.markNotificationsRead();
      expect(fake.calls, ['notifications read']);
      expect(repo.unreadNotificationCount, 0);
      expect(repo.notifications.length, 3, reason: 'read ones stay listed');

      // Nothing unread: nothing is sent.
      await repo.markNotificationsRead();
      expect(fake.calls.length, 1);
    });

    test('a new invitation shows up without a refresh', () async {
      final (repo, fake) = await _signedIn();
      await repo.markNotificationsRead();
      fake.someoneInvitesYou(_outingNamed(repo, 'Gym session at the RSF').id);
      await Future<void>.delayed(const Duration(milliseconds: 600));
      expect(repo.unreadNotificationCount, 1);
      expect(repo.notifications.first.kind, NotificationKind.invite);
    });

    test('signing out stops phone notifications for this device', () async {
      final (repo, fake) = await _signedIn();
      await repo.signOut();
      expect(fake.calls, ['set_push_token null', 'signOut']);
    });
  });

  group('texting from the host\'s phone', () {
    test('texts the server could not send are offered to the host once',
        () async {
      final (repo, fake) = await _signedIn();
      fake.deviceTextsWaiting = 2;
      final created = await repo.createOuting(OutingDraft()
        ..what = 'Quiet study table'
        ..category = Category.study
        ..placeName = 'Moffitt Library'
        ..startsAt = fixtureNow.add(const Duration(hours: 5)));
      await pumpEventQueue();
      expect(repo.textsWaitingFor(created.id), 2);

      final texts = await repo.claimDeviceTexts(created.id);
      expect(texts.phones, ['+15105550101', '+15105550102']);
      expect(texts.message, contains('Reply STOP'));
      // Opening Messages a second time doesn't go back to the server, which
      // would have nothing left to hand out.
      expect((await repo.claimDeviceTexts(created.id)).phones.length, 2);
      expect(
          fake.calls.where((c) => c.startsWith('claim_device_sms_targets')),
          hasLength(1));

      repo.dismissDeviceTexts(created.id);
      expect(repo.textsWaitingFor(created.id), 0);
    });

    test('the link fills in everyone and the text', () {
      const phones = ['+15105550101', '+15105550102'];
      expect(
        smsLink(phones, 'Boba run, tonight 8:00 PM',
                platform: TargetPlatform.android)
            .toString(),
        'sms:+15105550101,+15105550102?body=Boba%20run%2C%20tonight%208%3A00%20PM',
      );
      expect(
        smsLink(phones, 'Hi', platform: TargetPlatform.iOS).toString(),
        'sms:/open?addresses=+15105550101,+15105550102&body=Hi',
      );
    });
  });

  group('place search', () {
    test('real places come from the server', () async {
      final (repo, fake) = await _signedIn();
      fake.placeAnswer = [
        const Place('Asha Tea House', '2086 Center St, Berkeley', 37.8703, -122.2685),
      ];
      final found = await repo.searchPlaces(' asha ');
      expect(found!.single.name, 'Asha Tea House');
      expect(fake.calls.last, 'places-search asha');

      // No match: nothing better than the built-in list.
      fake.placeAnswer = [];
      expect(await repo.searchPlaces('zzzz'), isNull);
      // One letter isn't a search.
      expect(await repo.searchPlaces('a'), isNull);
      expect(fake.calls.where((c) => c.startsWith('places-search')).length, 2);
    });

    test('when it is not set up, the server is asked once and no more',
        () async {
      final (repo, fake) = await _signedIn();
      fake.placeAnswer = null; // the function has no Google Places key
      expect(await repo.searchPlaces('target'), isNull);
      expect(await repo.searchPlaces('target b'), isNull);
      expect(fake.calls.where((c) => c.startsWith('places-search')).length, 1);
    });

    test('demo mode only has the built-in list', () async {
      final repo = Repo(clock: () => fixtureNow)..signInAsDemoUser();
      expect(await repo.searchPlaces('asha'), isNull);
      expect(suggestPlaces('asha').single.name, 'Asha Tea House');
    });
  });

  group('approve requests', () {
    test('requests are read apart from who is going', () {
      final rows = loadFixture();
      final dinner = (rows['outings'] as List)
              .firstWhere((o) => o['what'] == 'Dinner at Crossroads')
          as Map<String, dynamic>;
      dinner['requires_approval'] = true;
      (dinner['outing_members'] as List).add({
        'user_id': 'someone-waiting',
        'status': 'requested',
        'joined_at': '2026-11-20T00:00:00Z',
      });

      final parsed = _snapshot(rows)
          .outings
          .firstWhere((o) => o.what == 'Dinner at Crossroads');
      expect(parsed.requiresApproval, isTrue);
      expect(parsed.requestedIds, ['someone-waiting']);
      expect(parsed.memberIds, isNot(contains('someone-waiting')));
    });

    test('joining asks first, and the request can be taken back', () async {
      final (repo, fake) = await _signedIn();
      final dinner = _outingNamed(repo, 'Dinner at Crossroads');
      ((fake.rows['outings'] as List).firstWhere((o) => o['id'] == dinner.id)
          as Map<String, dynamic>)['requires_approval'] = true;
      await repo.refresh();
      expect(repo.outing(dinner.id)!.requiresApproval, isTrue);

      await repo.joinOuting(dinner.id);
      expect(repo.outing(dinner.id)!.requestedIds, [repo.meId]);
      expect(repo.outing(dinner.id)!.memberIds, isNot(contains(repo.meId)));

      await repo.leaveOuting(dinner.id);
      expect(repo.outing(dinner.id)!.requestedIds, isEmpty);
    });

    test('the host hears about a request and answers it', () async {
      final (repo, fake) = await _signedIn();
      final mine = repo.outings.firstWhere(
          (o) => o.hostId == repo.meId && !o.cancelled && repo.isUpcoming(o));
      final asker = repo.people.keys.firstWhere((id) =>
          id != repo.meId &&
          !mine.memberIds.contains(id) &&
          !mine.requestedIds.contains(id));
      bool waiting() => repo.joinRequestsForMe
          .any((r) => r.outing.id == mine.id && r.userId == asker);
      expect(waiting(), isFalse);

      fake.someoneAsksToJoin(mine.id, asker);
      // Changes are gathered for a moment before reloading.
      await Future<void>.delayed(const Duration(milliseconds: 600));
      expect(waiting(), isTrue);
      expect(repo.hasNews, isTrue);

      await repo.respondJoinRequest(mine.id, asker, accept: true);
      await pumpEventQueue();
      // The answer is saved, then the asker's phone is told.
      expect(fake.calls.sublist(fake.calls.length - 2), [
        'respond_join_request ${mine.id} $asker accept=true',
        'notify-request ${mine.id}',
      ]);
      expect(repo.outing(mine.id)!.memberIds, contains(asker));
      expect(waiting(), isFalse);
    });

    test('asking to join tells the host\'s phone; an instant join doesn\'t',
        () async {
      final (repo, fake) = await _signedIn();
      // Open to everyone, so this is a request.
      final dinner = _outingNamed(repo, 'Dinner at Crossroads');
      await repo.joinOuting(dinner.id);
      await pumpEventQueue();
      expect(fake.calls, contains('notify-request ${dinner.id}'));

      // A group outing: she is simply in, and nobody needs telling.
      final gym = _outingNamed(repo, 'Gym session at the RSF');
      await repo.joinOuting(gym.id);
      await pumpEventQueue();
      expect(fake.calls, isNot(contains('notify-request ${gym.id}')));
    });

    test('a kind of notification this app doesn\'t know is left out', () {
      final rows = loadFixture();
      (rows['notifications'] as List).add({
        'id': '00000000-0000-4000-8000-00000000ffff',
        'outing_id': (rows['outings'] as List).first['id'],
        'kind': 'something_new',
        'actor_id': null,
        'read_at': null,
        'created_at': '2026-11-20T00:00:00Z',
      });
      final parsed = Snapshot.fromRows(
        me: rows['me'] as Map<String, dynamic>,
        profiles: rows['profiles'] as List,
        groups: rows['groups'] as List,
        friendships: rows['friendships'] as List,
        blocks: rows['blocks'] as List,
        outings: rows['outings'] as List,
        notifications: rows['notifications'] as List,
      );
      expect(parsed.notifications.map((n) => n.kind).toSet(), {
        NotificationKind.joinRequest,
        NotificationKind.requestAccepted,
        NotificationKind.invite,
        NotificationKind.cancelled,
      });
    });

    test('posting sends the "approve requests" choice', () async {
      final (repo, fake) = await _signedIn();
      // Open to everyone: on, though the host never ticked the box.
      final created = await repo.createOuting(OutingDraft()
        ..what = 'Quiet study table'
        ..category = Category.study
        ..placeName = 'Moffitt Library'
        ..startsAt = fixtureNow.add(const Duration(hours: 5)));
      expect(created.requiresApproval, isTrue);
      expect(fake.calls, contains('create_outing Quiet study table'));
    });

    test('posting sends the end, when the host gave one', () async {
      final (repo, _) = await _signedIn();
      final start = fixtureNow.add(const Duration(hours: 3));
      // A range of dates with no end time.
      final trip = await repo.createOuting(OutingDraft()
        ..what = 'Tahoe weekend'
        ..category = Category.trips
        ..placeName = 'Leaving from Unit 2'
        ..startsAt = start
        ..endsAt = start.add(const Duration(days: 2))
        ..hasEndTime = false);
      expect(trip.endsAt, start.add(const Duration(days: 2)));
      expect(trip.hasEndTime, isFalse);
      expect(trip.isMultiDay, isTrue);
      // It stays in the feed until it ends, not just for 2 hours.
      expect(trip.listedUntil, trip.endsAt);
    });
  });

  group('profile photo and handles', () {
    test('handles are read from the server and saved as one set', () async {
      final (repo, fake) = await _signedIn();
      // From the demo data: Maya lists two, Priya one, Alex none.
      expect(repo.me.socials, {
        SocialNetwork.instagram: 'tagalong.demo.maya',
        SocialNetwork.linkedin: 'tagalong-demo-maya',
      });
      expect(repo.person(_idOf(repo, 'Priya Shah')).socials,
          {SocialNetwork.tiktok: 'tagalong.demo.priya'});
      expect(repo.person(_idOf(repo, 'Alex Nguyen')).socials, isEmpty);

      await repo.updateProfile(
        name: 'Maya Rodriguez',
        year: '2nd year',
        major: 'Data Science',
        socials: {SocialNetwork.x: '@maya_r', SocialNetwork.instagram: ''},
      );
      expect(
          fake.calls,
          contains('updateProfile Maya Rodriguez|2nd year|Data Science|'
              '{"x":"maya_r"}'));
      expect(repo.me.socials, {SocialNetwork.x: 'maya_r'});
    });

    test('profile setup does not touch the handles', () async {
      final (repo, fake) = await _signedIn();
      await repo.updateProfile(
          name: 'Maya Rodriguez', year: '2nd year', major: 'Data Science');
      expect(fake.calls.last,
          'updateProfile Maya Rodriguez|2nd year|Data Science');
      expect(repo.me.socials, hasLength(2));
    });

    test('a new photo is uploaded, shown from its address, and replaces '
        'the old file', () async {
      final (repo, fake) = await _signedIn();
      expect(repo.hasPhoto, isFalse);
      expect(repo.photoUrl(repo.me), isNull);

      await repo.setPhoto(tinyPng);
      final first = repo.me.photoPath!;
      expect(first, startsWith('${repo.meId}/'));
      expect(first, endsWith('.png'));
      expect(fake.calls.last, startsWith('setPhoto image/png '));
      expect(repo.photoUrl(repo.me), 'https://photos.test/$first');
      expect(fake.photos.keys, [first]);

      // A second one takes its place; the first file is cleaned up.
      await repo.setPhoto(tinyPng);
      expect(fake.calls.last, endsWith('replacing=$first'));
      expect(repo.me.photoPath, isNot(first));
      expect(fake.photos.keys, [repo.me.photoPath]);

      await repo.removePhoto();
      expect(repo.hasPhoto, isFalse);
      expect(fake.photos, isEmpty);
    });

    test('something that is not a picture never reaches the server', () async {
      final (repo, fake) = await _signedIn();
      final sent = fake.calls.length;
      await expectLater(
        repo.setPhoto(Uint8List.fromList([1, 2, 3, 4])),
        throwsA(isA<RuleError>()),
      );
      expect(fake.calls.length, sent);
    });
  });

  group('the Friends page', () {
    test('its two lists are asked of the server, once per change', () async {
      final (repo, fake) = await _signedIn();
      final trip = _outingNamed(repo, 'South Bay trip to Santana Row');
      final jordan = _idOf(repo, 'Jordan Lee');
      final sam = _idOf(repo, 'Sam Kim');
      final dev = _idOf(repo, 'Dev Patel');
      fake.friendsOutingRows = [
        FriendsOutingRow(outingId: trip.id, friendIds: [jordan], goingCount: 3),
        // One the app hasn't loaded: skipped rather than shown half-empty.
        const FriendsOutingRow(
            outingId: 'not-loaded', friendIds: [], goingCount: 1),
      ];
      fake.suggestionRows = [
        SuggestionRow(userId: sam, sharedGroups: 1, groupName: 'Unit 2, Floor 4'),
        // Dev has a request waiting with Maya, so he is not a suggestion.
        SuggestionRow(userId: dev, outingWhat: 'Data 8 study session'),
      ];

      // Nothing until the answer arrives, and only one question.
      expect(repo.friendsOutings, isEmpty);
      expect(repo.suggestions, isEmpty);
      await pumpEventQueue();
      expect(fake.friendsListsAsked, 1);

      final going = repo.friendsOutings.single;
      expect(going.outing, trip);
      expect(going.names, 'Jordan');
      expect(repo.suggestions.single.person.id, sam);
      expect(repo.suggestions.single.reason, 'In Unit 2, Floor 4');
      expect(fake.friendsListsAsked, 1, reason: 'not asked again for a rebuild');

      // After the data changes, the next look asks again.
      await repo.refresh();
      repo.friendsOutings;
      await pumpEventQueue();
      expect(fake.friendsListsAsked, 2);
    });

    test('tagging along shows at once, and the outing leaves the list',
        () async {
      final (repo, fake) = await _signedIn();
      final trip = _outingNamed(repo, 'South Bay trip to Santana Row');
      fake.friendsOutingRows = [
        FriendsOutingRow(
            outingId: trip.id,
            friendIds: [_idOf(repo, 'Jordan Lee')],
            goingCount: 3),
      ];
      repo.friendsOutings;
      await pumpEventQueue();
      expect(repo.friendsOutings, hasLength(1));

      // The server hasn't answered yet...
      fake.holdNextChange = Completer<void>();
      final hold = fake.holdNextChange!;
      final joining = repo.joinOuting(trip.id);
      // ...but the app already shows the request (it is open to everyone,
      // so the host answers first) and has taken the card away.
      expect(trip.requestedIds, contains(repo.meId));
      expect(repo.friendsOutings, isEmpty);
      expect(fake.calls, isNot(contains('join_outing ${trip.id}')));

      hold.complete();
      await joining;
      expect(fake.calls, contains('join_outing ${trip.id}'));
      expect(_outingNamed(repo, trip.what).requestedIds, contains(repo.meId));
    });

    test('if the server says no, the tap is undone and the reason shown',
        () async {
      final (repo, fake) = await _signedIn();
      final trip = _outingNamed(repo, 'South Bay trip to Santana Row');
      final dev = _idOf(repo, 'Dev Patel');
      final sam = _idOf(repo, 'Sam Kim');
      final refused = throwsA(isA<RuleError>()
          .having((e) => e.message, 'message', 'Not this time.'));

      // Tag along.
      fake.refuseNextWith = 'Not this time.';
      await expectLater(repo.joinOuting(trip.id), refused);
      expect(trip.requestedIds, isNot(contains(repo.meId)));
      expect(trip.memberIds, isNot(contains(repo.meId)));

      // Accept: Dev is back among the requests, and not a friend.
      fake.refuseNextWith = 'Not this time.';
      await expectLater(
          repo.respondFriendRequest(dev, accept: true), refused);
      expect(repo.incomingRequests.map((p) => p.id), [dev]);
      expect(repo.areFriends(repo.meId, dev), isFalse);

      // Decline.
      fake.refuseNextWith = 'Not this time.';
      await expectLater(
          repo.respondFriendRequest(dev, accept: false), refused);
      expect(repo.incomingRequests.map((p) => p.id), [dev]);

      // Add.
      fake.refuseNextWith = 'Not this time.';
      await expectLater(repo.sendFriendRequest(sam), refused);
      expect(repo.friendStatus(sam), FriendStatus.none);
    });

    test('accept, decline and add show before the server answers', () async {
      final (repo, fake) = await _signedIn();
      final dev = _idOf(repo, 'Dev Patel');
      final sam = _idOf(repo, 'Sam Kim');

      var hold = fake.holdNextChange = Completer<void>();
      final accepting = repo.respondFriendRequest(dev, accept: true);
      expect(repo.incomingRequests, isEmpty);
      expect(repo.areFriends(repo.meId, dev), isTrue);
      hold.complete();
      await accepting;
      expect(repo.areFriends(repo.meId, dev), isTrue, reason: 'and it stuck');

      hold = fake.holdNextChange = Completer<void>();
      final adding = repo.sendFriendRequest(sam);
      expect(repo.friendStatus(sam), FriendStatus.requested);
      hold.complete();
      await adding;
      expect(repo.friendStatus(sam), FriendStatus.requested);
    });
  });

  group('staying live', () {
    test('someone else joining shows up without a refresh', () async {
      final (repo, fake) = await _signedIn();
      final dinner = _outingNamed(repo, 'Dinner at Crossroads');
      final before = dinner.goingCount;

      fake.someoneElseJoins(dinner.id, _idOf(repo, 'Sam Kim'));
      // Changes are gathered for a moment before reloading.
      await Future<void>.delayed(const Duration(milliseconds: 600));

      expect(repo.outing(dinner.id)!.goingCount, before + 1);
    });

    test('profile numbers come from the server', () async {
      final (repo, _) = await _signedIn();
      final jordan = _idOf(repo, 'Jordan Lee');
      // Locally only your own friendships are known.
      expect(repo.friendCount(jordan), 1);
      await repo.loadStats(jordan);
      expect(repo.friendCount(jordan), 3);
      expect(repo.hostedCount(jordan), 2);
      expect(repo.mutualFriendCount(jordan), 1);
    });

    // testWidgets, because it lets the test move the clock forward.
    testWidgets('reloading stops while the app is hidden and resumes at once',
        (tester) async {
      final fake = FakeBackend();
      final repo = Repo(clock: () => fixtureNow, backend: fake);
      fake.userSignsIn();
      await tester.pump();
      expect(repo.signedIn, isTrue);

      // On screen: the safety-net reload runs every 20 seconds.
      var loads = fake.loads;
      await tester.pump(const Duration(seconds: 21));
      expect(fake.loads, loads + 1);

      // Hidden (home screen, another app, another tab): nothing is asked.
      repo.appHidden();
      loads = fake.loads;
      await tester.pump(const Duration(minutes: 2));
      expect(fake.loads, loads);

      // Back: one reload straight away. Phones report both "shown" and
      // "resumed", which must not mean two reloads.
      repo.appShown();
      repo.appShown();
      await tester.pump();
      expect(fake.loads, loads + 1);
      // And the 20-second reload is running again.
      await tester.pump(const Duration(seconds: 21));
      expect(fake.loads, loads + 2);

      repo.dispose();
    });
  });
}
