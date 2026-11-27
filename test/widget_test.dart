import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:material_ui/material_ui.dart' show MaterialApp;
import 'package:tagalong_app/data/repo.dart';
import 'package:tagalong_app/data/repo_scope.dart';
import 'package:tagalong_app/main.dart';
import 'package:tagalong_app/models/category.dart';
import 'package:tagalong_app/models/outing.dart';
import 'package:tagalong_app/screens/outing_detail.dart';
import 'package:tagalong_app/screens/post_outing.dart';
import 'package:tagalong_app/widgets/friend_picker.dart' show CheckBox;

import 'fake_backend.dart';

/// Buttons, chips, tabs and other small labels are shown in capitals.
Finder label(String text) => find.text(text.toUpperCase());

void main() {
  // Tests run offline, so don't try to download the fonts.
  setUpAll(() => GoogleFonts.config.allowRuntimeFetching = false);

  group('demo mode', () {
    testWidgets('signed out shows the sign-in screen', (tester) async {
      await tester.pumpWidget(TagAlongApp(repo: Repo()));
      await tester.pumpAndSettle();

      expect(find.text('TagAlong'), findsOneWidget);
      expect(label('Continue with Google'), findsOneWidget);
      expect(
          find.text('Only @berkeley.edu accounts can sign in.'), findsOneWidget);
    });

    testWidgets('signed in shows the feed and both of its tabs',
        (tester) async {
      await tester.pumpWidget(TagAlongApp(repo: Repo()..signInAsDemoUser()));
      await tester.pumpAndSettle();

      expect(label('Hi, Kaushik'), findsOneWidget);
      expect(find.text('What\'s happening'), findsOneWidget);
      expect(label('Explore'), findsOneWidget);

      // Friends & Groups holds the boba run from the Figma file.
      await tester.tap(label('Friends & Groups'));
      await tester.pumpAndSettle();
      expect(find.text('Boba run on Telegraph'), findsOneWidget);
    });
  });

  group('notifications inbox', () {
    testWidgets('the bell opens the inbox, and a row opens its outing',
        (tester) async {
      await tester.pumpWidget(TagAlongApp(repo: Repo()..signInAsDemoUser()));
      await tester.pumpAndSettle();

      await tester.tap(find.byKey(const ValueKey('notifications-bell')));
      await tester.pumpAndSettle();
      expect(find.text('Notifications'), findsOneWidget);
      // The demo student was invited to several outings by friends and groups.
      expect(find.textContaining('invited you'), findsWidgets);
      expect(label('New'), findsWidgets);

      await tester.tap(find.textContaining('invited you').first);
      await tester.pumpAndSettle();
      expect(find.text('Outing'), findsOneWidget);
      expect(label('Join outing'), findsOneWidget);
    });
  });

  group('approve requests', () {
    testWidgets('the host sees who is asking and can accept', (tester) async {
      // A tall phone, so the request cards aren't under the bottom bar.
      tester.view.physicalSize = const Size(600, 1700);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);

      await tester.pumpWidget(TagAlongApp(repo: Repo()..signInAsDemoUser()));
      await tester.pumpAndSettle();

      // The inbox lists the people waiting for an answer first.
      await tester.tap(find.byKey(const ValueKey('notifications-bell')));
      await tester.pumpAndSettle();
      expect(find.text('Waiting for your answer'), findsOneWidget);
      await tester.tap(find.text('Zoe asked to join'));
      await tester.pumpAndSettle();

      // The outing has both requests, each with Accept and Decline.
      final card = find.byKey(const ValueKey('join-request-zoe'));
      await tester.scrollUntilVisible(card, 200,
          scrollable: find.byType(Scrollable).last);
      expect(find.text('Asking to join · 2'), findsOneWidget);
      await tester.tap(
          find.descendant(of: card, matching: label('Accept')));
      await tester.pumpAndSettle();
      expect(find.text('Zoe is going.'), findsOneWidget);
      expect(find.text('Asking to join · 1'), findsOneWidget);
      expect(card, findsNothing);
    });

    testWidgets('a joiner asks, then can take the request back',
        (tester) async {
      await tester.pumpWidget(TagAlongApp(repo: Repo()..signInAsDemoUser()));
      await tester.pumpAndSettle();

      // Alex approves each person for board games.
      final games = find.text('Board games at Victory Point');
      // The feed itself, not one of the sideways rows of chips inside it.
      final feed = find
          .byWidgetPredicate(
              (w) => w is Scrollable && w.axisDirection == AxisDirection.down)
          .first;
      await tester.scrollUntilVisible(games, 200, scrollable: feed);
      await tester.ensureVisible(games);
      await tester.pumpAndSettle();
      await tester.tap(games);
      await tester.pumpAndSettle();
      expect(find.text('Alex approves each person before they join'),
          findsOneWidget);

      await tester.tap(label('Ask to join'));
      await tester.pumpAndSettle();
      expect(label('Withdraw request'), findsOneWidget);
      expect(find.text('Waiting for Alex'), findsOneWidget);

      await tester.tap(label('Withdraw request'));
      await tester.pumpAndSettle();
      expect(label('Ask to join'), findsOneWidget);
    });
  });

  group('who has to ask to join', () {
    testWidgets('open to everyone locks approval on; friends makes it a choice',
        (tester) async {
      // A tall phone, so the whole form fits without scrolling.
      tester.view.physicalSize = const Size(600, 1700);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);

      await tester.pumpWidget(RepoScope(
        repo: Repo()..signInAsDemoUser(),
        child: const MaterialApp(home: PostOutingScreen()),
      ));
      await tester.pumpAndSettle();
      final box = find.byKey(const ValueKey('approve-requests'));
      bool ticked() => tester
          .widget<CheckBox>(
              find.descendant(of: box, matching: find.byType(CheckBox)))
          .checked;

      await tester.tap(label('Everyone'));
      await tester.pumpAndSettle();
      expect(ticked(), isTrue);
      expect(find.textContaining('Always on'), findsOneWidget);
      // Tapping the box changes nothing while it is open to everyone.
      await tester.tap(box);
      await tester.pumpAndSettle();
      expect(ticked(), isTrue);

      // Friends only: off until the host ticks it.
      await tester.tap(label('Friends'));
      await tester.pumpAndSettle();
      expect(ticked(), isFalse);
      expect(find.textContaining('Your choice'), findsOneWidget);
      await tester.tap(box);
      await tester.pumpAndSettle();
      expect(ticked(), isTrue);

      // And back to everyone: on again, whatever was chosen.
      await tester.tap(box);
      await tester.pumpAndSettle();
      expect(ticked(), isFalse);
      await tester.tap(label('Everyone'));
      await tester.pumpAndSettle();
      expect(ticked(), isTrue);
    });
  });

  group("texting from the host's phone", () {
    testWidgets('the outing page offers to open Messages', (tester) async {
      // A tall phone, so the whole outing page fits without scrolling.
      tester.view.physicalSize = const Size(600, 1500);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);

      // The server has no texting account and two invited people chose texts.
      final fake = FakeBackend()..deviceTextsWaiting = 2;
      final repo = Repo(clock: () => fixtureNow, backend: fake);
      fake.userSignsIn();
      await tester.pump();
      final created = await repo.createOuting(OutingDraft()
        ..what = 'Quiet study table'
        ..category = Category.study
        ..placeName = 'Moffitt Library'
        ..startsAt = fixtureNow.add(const Duration(hours: 5)));
      await tester.pump();

      await tester.pumpWidget(RepoScope(
        repo: repo,
        child: MaterialApp(home: OutingDetailScreen(outingId: created.id)),
      ));
      await tester.pumpAndSettle();
      expect(find.text('2 people asked to be texted'), findsOneWidget);

      await tester.tap(label('Open Messages'));
      await tester.pump();
      // Opening Messages asks the phone itself, outside the test's clock.
      await tester.runAsync(
          () => Future<void>.delayed(const Duration(milliseconds: 100)));
      await tester.pumpAndSettle();
      expect(fake.calls, contains('claim_device_sms_targets ${created.id}'));
      // A test has no Messages app. The host is told and the card stays.
      expect(find.text("Couldn't open Messages on this device."),
          findsOneWidget);
      expect(find.text('2 people asked to be texted'), findsOneWidget);

      await tester.tap(label('Done'));
      await tester.pumpAndSettle();
      expect(find.text('2 people asked to be texted'), findsNothing);

      await tester.pumpWidget(const SizedBox());
      repo.dispose();
    });
  });

  group('connected', () {
    testWidgets('Google sign-in leads to the feed, and asking to join works',
        (tester) async {
      final fake = FakeBackend();
      final repo = Repo(clock: () => fixtureNow, backend: fake);
      await tester.pumpWidget(TagAlongApp(repo: repo));
      await tester.pump();

      // Still checking for a saved session: a spinner, no button yet.
      expect(label('Continue with Google'), findsNothing);

      fake.noSavedSession();
      await tester.pumpAndSettle();
      await tester.tap(label('Continue with Google'));
      await tester.pump();
      expect(fake.calls, ['signInWithGoogle returnTo=null']);

      // Google sends the student back signed in.
      fake.userSignsIn();
      await tester.pumpAndSettle();
      expect(label('Hi, Maya'), findsOneWidget);
      expect(find.text('Target run on Shattuck'), findsOneWidget);

      // Open an outing she isn't in yet. It is open to everyone, so she asks.
      final dinner = find.text('Dinner at Crossroads');
      await tester.scrollUntilVisible(dinner, 200,
          scrollable: find.byType(Scrollable).last);
      await tester.ensureVisible(dinner);
      await tester.pumpAndSettle();
      await tester.tap(dinner);
      await tester.pumpAndSettle();
      expect(find.text('Hosted by Elena P.'), findsOneWidget);
      expect(find.text('Elena approves each person before they join'),
          findsOneWidget);
      await tester.tap(label('Ask to join'));
      await tester.pumpAndSettle();
      // The request is saved, then the host's phone is told.
      expect(fake.calls.sublist(fake.calls.length - 2), [
        startsWith('join_outing '),
        startsWith('notify-request '),
      ]);
      expect(label('Withdraw request'), findsOneWidget);

      // Take the app down before the Repo, which owns a reload timer.
      await tester.pumpWidget(const SizedBox());
      repo.dispose();
    });

    testWidgets('the inbox shows who is waiting and the answers received',
        (tester) async {
      final fake = FakeBackend();
      final repo = Repo(clock: () => fixtureNow, backend: fake);
      await tester.pumpWidget(TagAlongApp(repo: repo));
      fake.userSignsIn();
      await tester.pumpAndSettle();

      await tester.tap(find.byKey(const ValueKey('notifications-bell')));
      await tester.pumpAndSettle();
      // Dev is waiting on Maya's study session...
      expect(find.text('Waiting for your answer'), findsOneWidget);
      expect(find.text('Dev asked to join'), findsOneWidget);
      // ...and Noah has let her into his pizza outing.
      expect(find.text('Noah accepted your request'), findsOneWidget);
      expect(find.text('Jordan invited you'), findsOneWidget);

      await tester.pumpWidget(const SizedBox());
      repo.dispose();
    });

    testWidgets('a refused account sees the reason on the sign-in screen',
        (tester) async {
      final fake = FakeBackend();
      final repo = Repo(backend: fake);
      await tester.pumpWidget(TagAlongApp(repo: repo));
      fake.signInIsRefused('Only @berkeley.edu accounts can sign in.');
      await tester.pumpAndSettle();

      expect(label('Continue with Google'), findsOneWidget);
      expect(
          find.text('Only @berkeley.edu accounts can sign in.'), findsOneWidget);

      await tester.pumpWidget(const SizedBox());
      repo.dispose();
    });
  });
}
