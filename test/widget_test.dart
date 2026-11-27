import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:tagalong_app/data/repo.dart';
import 'package:tagalong_app/main.dart';

import 'fake_backend.dart';

void main() {
  // Tests run offline, so don't try to download the Inter font.
  setUpAll(() => GoogleFonts.config.allowRuntimeFetching = false);

  group('demo mode', () {
    testWidgets('signed out shows the sign-in screen', (tester) async {
      await tester.pumpWidget(TagAlongApp(repo: Repo()));
      await tester.pumpAndSettle();

      expect(find.text('TagAlong'), findsOneWidget);
      expect(find.text('Continue with Google'), findsOneWidget);
      expect(
          find.text('Only @berkeley.edu accounts can sign in.'), findsOneWidget);
    });

    testWidgets('signed in shows the feed and both of its tabs',
        (tester) async {
      await tester.pumpWidget(TagAlongApp(repo: Repo()..signInAsDemoUser()));
      await tester.pumpAndSettle();

      expect(find.text('Hi, Kaushik'), findsOneWidget);
      expect(find.text('What\'s happening'), findsOneWidget);
      expect(find.text('Explore'), findsOneWidget);

      // Friends & Groups holds the boba run from the Figma file.
      await tester.tap(find.text('Friends & Groups'));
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
      expect(find.text('New'), findsWidgets);

      await tester.tap(find.textContaining('invited you').first);
      await tester.pumpAndSettle();
      expect(find.text('Outing'), findsOneWidget);
      expect(find.text('Join outing'), findsOneWidget);
    });
  });

  group('connected', () {
    testWidgets('Google sign-in leads to the feed, and joining works',
        (tester) async {
      final fake = FakeBackend();
      final repo = Repo(clock: () => fixtureNow, backend: fake);
      await tester.pumpWidget(TagAlongApp(repo: repo));
      await tester.pump();

      // Still checking for a saved session: a spinner, no button yet.
      expect(find.text('Continue with Google'), findsNothing);

      fake.noSavedSession();
      await tester.pumpAndSettle();
      await tester.tap(find.text('Continue with Google'));
      await tester.pump();
      expect(fake.calls, ['signInWithGoogle returnTo=null']);

      // Google sends the student back signed in.
      fake.userSignsIn();
      await tester.pumpAndSettle();
      expect(find.text('Hi, Maya'), findsOneWidget);
      expect(find.text('Target run on Shattuck'), findsOneWidget);

      // Open an outing she isn't in yet and join it.
      final dinner = find.text('Dinner at Crossroads');
      await tester.scrollUntilVisible(dinner, 200,
          scrollable: find.byType(Scrollable).last);
      await tester.ensureVisible(dinner);
      await tester.pumpAndSettle();
      await tester.tap(dinner);
      await tester.pumpAndSettle();
      expect(find.text('Hosted by Elena P.'), findsOneWidget);
      await tester.tap(find.text('Join outing'));
      await tester.pumpAndSettle();
      expect(fake.calls.last, startsWith('join_outing '));
      expect(find.text('Leave outing'), findsOneWidget);

      // Take the app down before the Repo, which owns a reload timer.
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

      expect(find.text('Continue with Google'), findsOneWidget);
      expect(
          find.text('Only @berkeley.edu accounts can sign in.'), findsOneWidget);

      await tester.pumpWidget(const SizedBox());
      repo.dispose();
    });
  });
}
