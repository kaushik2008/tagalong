import 'package:flutter/gestures.dart' show PointerDeviceKind;
import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:material_ui/material_ui.dart' show MaterialApp;
import 'package:tagalong_app/data/repo.dart';
import 'package:tagalong_app/data/repo_scope.dart';
import 'package:tagalong_app/main.dart';
import 'package:tagalong_app/models/category.dart';
import 'package:tagalong_app/models/outing.dart';
import 'package:tagalong_app/models/social.dart';
import 'package:tagalong_app/screens/outing_detail.dart';
import 'package:tagalong_app/screens/post_outing.dart';
import 'package:tagalong_app/services/links.dart';
import 'package:tagalong_app/services/photo_picker.dart';
import 'package:tagalong_app/theme.dart';
import 'package:tagalong_app/widgets/app_icon.dart';
import 'package:tagalong_app/widgets/bottom_nav.dart';
import 'package:tagalong_app/widgets/friend_picker.dart' show CheckBox;
import 'package:tagalong_app/widgets/outing_card.dart';
import 'package:tagalong_app/widgets/profile_photo.dart';
import 'package:tagalong_app/widgets/side_nav.dart';
import 'package:tagalong_app/widgets/stamp.dart';
import 'package:tagalong_app/widgets/wide.dart';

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

  group('the feed', () {
    testWidgets('every outing is a white card that turns navy under the mouse',
        (tester) async {
      await tester.pumpWidget(TagAlongApp(repo: Repo()..signInAsDemoUser()));
      await tester.pumpAndSettle();

      // No loud "next up" card any more: the soonest outing is an ordinary
      // card, under the heading like the rest.
      expect(find.byType(HighlightCard), findsNothing);
      final first = find.byType(OutingCardView).first;
      expect(
        tester.getTopLeft(first).dy,
        greaterThan(tester.getTopLeft(find.text('Coming up near you')).dy),
      );

      Color colorOf(Finder card) => tester
          .widget<Stamp>(
              find.descendant(of: card, matching: find.byType(Stamp)).first)
          .color;
      expect(colorOf(first), AppColors.surface);

      // With the mouse over it, it is navy; when the mouse leaves, white.
      final mouse = await tester.createGesture(kind: PointerDeviceKind.mouse);
      await mouse.addPointer(location: Offset.zero);
      addTearDown(mouse.removePointer);
      await mouse.moveTo(tester.getCenter(first));
      await tester.pumpAndSettle();
      expect(colorOf(first), AppColors.secondary);
      await mouse.moveTo(Offset.zero);
      await tester.pumpAndSettle();
      expect(colorOf(first), AppColors.surface);
    });

    testWidgets('"Now" and "Tonight" are one "Today" chip', (tester) async {
      await tester.pumpWidget(TagAlongApp(repo: Repo()..signInAsDemoUser()));
      await tester.pumpAndSettle();

      expect(label('Today'), findsOneWidget);
      expect(label('Tomorrow'), findsOneWidget);
      expect(label('Now'), findsNothing);
      expect(label('Tonight'), findsNothing);

      await tester.tap(label('Today'));
      await tester.pumpAndSettle();
      expect(find.text('Today near you'), findsOneWidget);
    });
  });

  group('profile photo and handles', () {
    testWidgets('handles added in Settings show on the profile and open',
        (tester) async {
      // Tall, so the whole Settings page is on screen.
      tester.view.physicalSize = const Size(600, 2600);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);
      final opened = <Uri>[];
      final realOpen = Links.open;
      Links.open = (link) async {
        opened.add(link);
        return true;
      };
      addTearDown(() => Links.open = realOpen);

      final repo = Repo()..signInAsDemoUser();
      await tester.pumpWidget(TagAlongApp(repo: repo));
      await tester.pumpAndSettle();

      // Nobody has to list anything: the profile only offers.
      await tester.tap(label('Profile'));
      await tester.pumpAndSettle();
      await tester.tap(label('Add your socials'));
      await tester.pumpAndSettle();
      expect(find.text('Social handles'), findsOneWidget);
      for (final network in SocialNetwork.values) {
        expect(find.byKey(ValueKey('social-field-${network.name}')),
            findsOneWidget);
      }

      // Just one of the seven, typed the way people write handles.
      await tester.enterText(
        find.descendant(
          of: find.byKey(const ValueKey('social-field-instagram')),
          matching: find.byType(EditableText),
        ),
        '@kaushik.c',
      );
      await tester.tap(label('Save profile'));
      await tester.pumpAndSettle();
      expect(repo.me.socials, {SocialNetwork.instagram: 'kaushik.c'});

      // Back on the profile it is a button that opens Instagram.
      await tester.tap(find.byWidgetPredicate(
          (w) => w is AppIcon && w.icon == AppIcons.chevronLeft));
      await tester.pumpAndSettle();
      expect(label('Add your socials'), findsNothing);
      await tester.tap(find.text('@kaushik.c'));
      await tester.pumpAndSettle();
      expect(opened.single.toString(), 'https://www.instagram.com/kaushik.c/');
    });

    testWidgets('picking a photo puts it on the profile', (tester) async {
      final realPick = PhotoPicker.pick;
      PhotoPicker.pick = () async => tinyPng;
      addTearDown(() => PhotoPicker.pick = realPick);

      final repo = Repo()..signInAsDemoUser();
      await tester.pumpWidget(TagAlongApp(repo: repo));
      await tester.pumpAndSettle();
      await tester.tap(label('Profile'));
      await tester.pumpAndSettle();
      expect(repo.hasPhoto, isFalse);
      expect(
          find.descendant(
              of: find.byType(MyAvatar), matching: find.byType(Image)),
          findsNothing);

      await tester.tap(find.byKey(const ValueKey('change-photo')));
      await tester.pumpAndSettle();
      expect(repo.hasPhoto, isTrue);
      expect(find.text('Photo updated.'), findsOneWidget);
      expect(
          find.descendant(
              of: find.byType(MyAvatar), matching: find.byType(Image)),
          findsOneWidget);
    });
  });

  group('the website on a laptop', () {
    testWidgets('uses the whole window: side menu, columns, map by the feed',
        (tester) async {
      Wide.onWeb = true;
      addTearDown(() => Wide.onWeb = false);
      tester.view.physicalSize = const Size(1440, 900);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);

      await tester.pumpWidget(TagAlongApp(repo: Repo()..signInAsDemoUser()));
      await tester.pumpAndSettle();

      // A side menu instead of the bottom tabs.
      expect(find.byType(SideNav), findsOneWidget);
      expect(find.byType(BottomNav), findsNothing);
      // The map sits beside the list and reaches the window's right edge.
      final map = find.byKey(const ValueKey('feed-map'));
      expect(tester.getTopRight(map).dx, 1440);
      // Cards sit side by side, not in one narrow column.
      final cards = find.byType(OutingCardView);
      expect(tester.getTopLeft(cards.at(1)).dy,
          tester.getTopLeft(cards.at(0)).dy);
      expect(tester.getTopLeft(cards.at(1)).dx,
          greaterThan(tester.getTopRight(cards.at(0)).dx));

      // An outing's page keeps the menu and puts "Who's going" beside the
      // details.
      await tester.tap(cards.first);
      await tester.pumpAndSettle();
      expect(find.byType(SideNav), findsOneWidget);
      expect(find.text('Outing'), findsOneWidget);
      expect(
        tester.getTopLeft(find.textContaining('Who\'s going')).dx,
        greaterThan(tester.getTopLeft(find.text('Outing')).dx + 400),
      );

      // So do the other pages.
      for (final page in ['Groups', 'Friends', 'Notifications', 'Profile']) {
        await tester.tap(find.descendant(
            of: find.byType(SideNav), matching: label(page)));
        await tester.pumpAndSettle();
        expect(find.byType(SideNav), findsOneWidget, reason: page);
      }
      await tester.tap(find.descendant(
          of: find.byType(SideNav), matching: label('Settings')));
      await tester.pumpAndSettle();
      expect(find.text('Social handles'), findsOneWidget);
      await tester.tap(find.descendant(
          of: find.byType(SideNav), matching: label('Post an outing')));
      await tester.pumpAndSettle();
      expect(find.text('New outing'), findsOneWidget);
      expect(find.byType(SideNav), findsOneWidget);
    });

    testWidgets('the sign-in page fills the window too', (tester) async {
      Wide.onWeb = true;
      addTearDown(() => Wide.onWeb = false);
      tester.view.physicalSize = const Size(1440, 900);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);

      await tester.pumpWidget(TagAlongApp(repo: Repo()));
      await tester.pumpAndSettle();

      // What TagAlong is on the left half, sign-in on the right half.
      expect(find.textContaining('Going somewhere?'), findsOneWidget);
      expect(tester.getCenter(label('Continue with Google')).dx,
          greaterThan(720));
      expect(find.byType(SideNav), findsNothing);
    });

    testWidgets('a narrow window, and the phone app, keep the phone layout',
        (tester) async {
      addTearDown(() => Wide.onWeb = false);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);

      // The website in a phone-sized window.
      Wide.onWeb = true;
      tester.view.physicalSize = const Size(500, 900);
      await tester.pumpWidget(TagAlongApp(repo: Repo()..signInAsDemoUser()));
      await tester.pumpAndSettle();
      expect(find.byType(BottomNav), findsOneWidget);
      expect(find.byType(SideNav), findsNothing);
      expect(find.byKey(const ValueKey('feed-map')), findsNothing);

      // The app itself, even on a screen as large as a laptop's: still the
      // phone layout, in its 600 px column.
      Wide.onWeb = false;
      tester.view.physicalSize = const Size(1440, 900);
      await tester.pumpAndSettle();
      expect(find.byType(BottomNav), findsOneWidget);
      expect(find.byType(SideNav), findsNothing);
      expect(tester.getSize(find.byType(BottomNav)).width, 600);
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
