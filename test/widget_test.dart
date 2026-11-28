import 'dart:typed_data';

import 'package:flutter/gestures.dart' show PointerDeviceKind;
import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:image/image.dart' as img;
import 'package:material_ui/material_ui.dart'
    show DatePickerDialog, MaterialApp, TimePickerDialog, showDialog;
import 'package:tagalong_app/data/repo.dart';
import 'package:tagalong_app/data/repo_scope.dart';
import 'package:tagalong_app/main.dart';
import 'package:tagalong_app/models/category.dart';
import 'package:tagalong_app/models/outing.dart';
import 'package:tagalong_app/models/person.dart';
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
import 'package:tagalong_app/widgets/outing_map.dart';
import 'package:tagalong_app/widgets/photo_crop.dart';
import 'package:tagalong_app/widgets/pick_chip.dart';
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

  group('the Past chip', () {
    testWidgets('lists outings that are over, a heading for each day',
        (tester) async {
      tester.view.physicalSize = const Size(600, 3000);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);

      // A Wednesday at noon. The demo data has outings from the day
      // before, three days before and six days before.
      final repo = Repo(clock: () => DateTime(2026, 11, 18, 12))
        ..signInAsDemoUser();
      await tester.pumpWidget(TagAlongApp(repo: repo));
      await tester.pumpAndSettle();
      expect(find.text('Dumpling night at Great China'), findsNothing);

      final past = find.widgetWithText(PickChip, 'PAST');
      await tester.dragUntilVisible(
          past, find.widgetWithText(PickChip, 'TODAY'), const Offset(-200, 0));
      await tester.tap(past);
      await tester.pumpAndSettle();

      expect(find.text('Past near you'), findsOneWidget);
      // Always by date, so no "Soonest first" switch here.
      expect(find.text('Soonest first'), findsNothing);
      // The most recent day first.
      final days = [
        label('Yesterday'),
        label('Sun, Nov 15'),
        label('Thu, Nov 12'),
      ];
      final outings = [
        find.text('Intramural soccer at Underhill'),
        find.text('Dumpling night at Great China'),
        find.text('Haas career fair walkthrough'),
      ];
      var above = tester.getTopLeft(find.text('Past near you')).dy;
      for (var i = 0; i < 3; i++) {
        expect(tester.getTopLeft(days[i]).dy, greaterThan(above));
        expect(tester.getTopLeft(outings[i]).dy,
            greaterThan(tester.getTopLeft(days[i]).dy));
        above = tester.getTopLeft(outings[i]).dy;
      }
      // Nothing still to come is mixed in, and they are all marked as over.
      expect(find.byType(OutingCardView), findsNWidgets(3));
      expect(find.byKey(const ValueKey('ended-scrim')), findsNWidgets(3));

      // Tapping it again goes back to what is coming up.
      await tester.tap(past);
      await tester.pumpAndSettle();
      expect(find.text('Coming up near you'), findsOneWidget);
      expect(find.text('Dumpling night at Great China'), findsNothing);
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
      // The crop pop-up has a test of its own, below. Here it is skipped,
      // noting that it was asked.
      final cropped = <int>[];
      final realCrop = PhotoCropper.crop;
      PhotoCropper.crop = (context, picture) async {
        cropped.add(picture.length);
        return picture;
      };
      addTearDown(() => PhotoCropper.crop = realCrop);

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
      expect(cropped, [tinyPng.length], reason: 'cropped before it goes up');
      expect(repo.hasPhoto, isTrue);
      expect(find.text('Photo updated.'), findsOneWidget);
      expect(
          find.descendant(
              of: find.byType(MyAvatar), matching: find.byType(Image)),
          findsOneWidget);
    });
  });

  group('cropping a profile photo', () {
    test('the crop is the part of the picture inside the frame', () {
      const picture = Size(400, 200);
      // A 100 px frame: the 200 px tall picture fills it at half size, with
      // its middle showing.
      expect(
        cropRect(
            picture: picture, frame: 100, scale: 1, offset: const Offset(-50, 0)),
        const Rect.fromLTWH(100, 0, 200, 200),
      );
      // Zoomed in twice as far, at the top-left corner.
      expect(
        cropRect(picture: picture, frame: 100, scale: 2, offset: Offset.zero),
        const Rect.fromLTWH(0, 0, 100, 100),
      );
    });

    testWidgets('the pop-up frames the picture and gives back a small JPG',
        (tester) async {
      final image = await tester
          .runAsync(() => createTestImage(width: 400, height: 200));
      Uint8List? result;
      var closed = false;
      await tester.pumpWidget(MaterialApp(
        theme: buildTheme(),
        home: Builder(
          builder: (context) => Center(
            child: GestureDetector(
              onTap: () async {
                result = await showDialog<Uint8List>(
                  context: context,
                  builder: (_) => PhotoCropDialog(image: image!),
                );
                closed = true;
              },
              child: const Text('open'),
            ),
          ),
        ),
      ));
      await tester.tap(find.text('open'));
      await tester.pumpAndSettle();

      expect(find.text('Crop your photo'), findsOneWidget);
      final frame = tester.getSize(find.byKey(const ValueKey('crop-frame')));
      expect(frame.width, frame.height, reason: 'a square frame');

      // Zoom in once: the frame now shows 200 / 1.25 = 160 px of the picture.
      await tester.tap(find.text('+'));
      await tester.pump();
      await tester.tap(label('Use photo'));
      // Cutting and encoding happen off the test's fake clock.
      for (var i = 0; i < 100 && !closed; i++) {
        await tester.runAsync(
            () => Future<void>.delayed(const Duration(milliseconds: 20)));
        await tester.pump();
      }
      await tester.pumpAndSettle();

      expect(closed, isTrue);
      expect(result!.sublist(0, 3), [0xFF, 0xD8, 0xFF], reason: 'a JPG');
      final saved = img.decodeJpg(result!)!;
      expect((saved.width, saved.height), (160, 160));
    });

    testWidgets('Cancel gives nothing back', (tester) async {
      final image =
          await tester.runAsync(() => createTestImage(width: 50, height: 80));
      Object? result = 'not closed';
      await tester.pumpWidget(MaterialApp(
        theme: buildTheme(),
        home: Builder(
          builder: (context) => Center(
            child: GestureDetector(
              onTap: () async => result = await showDialog<Uint8List>(
                context: context,
                builder: (_) => PhotoCropDialog(image: image!),
              ),
              child: const Text('open'),
            ),
          ),
        ),
      ));
      await tester.tap(find.text('open'));
      await tester.pumpAndSettle();
      await tester.tap(label('Cancel'));
      await tester.pumpAndSettle();
      expect(result, isNull);
    });
  });

  group('colours under the mouse', () {
    testWidgets('a filter chip takes its own colour, a day chip turns navy',
        (tester) async {
      await tester.pumpWidget(TagAlongApp(repo: Repo()..signInAsDemoUser()));
      await tester.pumpAndSettle();

      Color colorOf(String chip) => tester
          .widget<Stamp>(find.descendant(
            of: find.widgetWithText(PickChip, chip.toUpperCase()),
            matching: find.byType(Stamp),
          ))
          .color;
      Offset middleOf(String chip) => tester
          .getCenter(find.widgetWithText(PickChip, chip.toUpperCase()));
      expect(colorOf('Today'), AppColors.surface);
      expect(colorOf('Food'), AppColors.surface);

      final mouse = await tester.createGesture(kind: PointerDeviceKind.mouse);
      await mouse.addPointer(location: Offset.zero);
      addTearDown(mouse.removePointer);

      await mouse.moveTo(middleOf('Today'));
      await tester.pumpAndSettle();
      expect(colorOf('Today'), AppColors.secondary);

      Finder dotOn(String chip) => find.descendant(
            of: find.widgetWithText(PickChip, chip.toUpperCase()),
            matching: find.byType(CategoryDot),
          );
      expect(dotOn('Food'), findsOneWidget);

      await mouse.moveTo(middleOf('Food'));
      await tester.pumpAndSettle();
      expect(colorOf('Food'), Category.food.color);
      expect(colorOf('Today'), AppColors.surface, reason: 'the mouse left it');
      // The chip is its colour now, so the dot is gone and the label sits
      // in the middle of the chip, which stays the size it was.
      final chip = find.descendant(
        of: find.widgetWithText(PickChip, 'FOOD'),
        matching: find.byType(Stamp),
      );
      expect(dotOn('Food'), findsNothing);
      expect(tester.getCenter(label('Food')).dx,
          closeTo(tester.getCenter(chip).dx, 0.01));
      final hoveredSize = tester.getSize(chip);
      // The dot is back when the mouse leaves, with the label beside it.
      await mouse.moveTo(Offset.zero);
      await tester.pumpAndSettle();
      expect(dotOn('Food'), findsOneWidget);
      expect(tester.getSize(chip), hoveredSize);
      expect(tester.getCenter(label('Food')).dx,
          greaterThan(tester.getCenter(chip).dx));
    });

    testWidgets('"Friends going" is a chip on Explore only', (tester) async {
      await tester.pumpWidget(TagAlongApp(repo: Repo()..signInAsDemoUser()));
      await tester.pumpAndSettle();
      final chip = find.widgetWithText(PickChip, 'FRIENDS GOING');
      await tester.dragUntilVisible(
          chip, find.widgetWithText(PickChip, 'FOOD'), const Offset(-200, 0));
      expect(chip, findsOneWidget);
      // Switched on, then over to Friends & Groups: the chip is gone, and
      // it no longer narrows the list there.
      await tester.tap(chip);
      await tester.tap(label('Friends & Groups'));
      await tester.pumpAndSettle();
      expect(chip, findsNothing);
      expect(find.text('Boba run on Telegraph'), findsOneWidget);
    });

    testWidgets('map pins are gold, and navy when picked or under the mouse',
        (tester) async {
      await tester.pumpWidget(MaterialApp(
        theme: buildTheme(),
        home: Center(
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              MapPin(key: const ValueKey('idle'), onTap: () {}),
              MapPin(key: const ValueKey('picked'), selected: true, onTap: () {}),
            ],
          ),
        ),
      ));
      Color? colorOf(String pin) => (tester
              .widget<Container>(find.descendant(
                of: find.byKey(ValueKey(pin)),
                matching: find.byType(Container),
              ))
              .decoration as BoxDecoration)
          .color;
      expect(colorOf('idle'), AppColors.primary);
      expect(colorOf('picked'), AppColors.secondary);

      final mouse = await tester.createGesture(kind: PointerDeviceKind.mouse);
      await mouse.addPointer(location: Offset.zero);
      addTearDown(mouse.removePointer);
      await mouse.moveTo(tester.getCenter(find.byKey(const ValueKey('idle'))));
      await tester.pump();
      expect(colorOf('idle'), AppColors.secondary);
    });
  });

  group('arrows on the filter rows', () {
    testWidgets('slide a row along, and are only there when there is more',
        (tester) async {
      await tester.pumpWidget(TagAlongApp(repo: Repo()..signInAsDemoUser()));
      await tester.pumpAndSettle();

      Finder arrow(Finder row, String which) => find.descendant(
          of: row, matching: find.byKey(ValueKey('chips-$which')));
      // The day chips all fit on this screen: no arrows on that row.
      final days = find.byType(ChipScroller).first;
      expect(arrow(days, 'more'), findsNothing);
      expect(arrow(days, 'back'), findsNothing);

      // The category chips don't: an arrow on the right, where they go on.
      final row = find.byType(ChipScroller).last;
      final more = arrow(row, 'more');
      final back = arrow(row, 'back');
      final first = find.widgetWithText(PickChip, 'FOOD');
      final last = find.widgetWithText(PickChip, 'FRIENDS GOING');
      expect(more, findsOneWidget);
      expect(back, findsNothing, reason: 'nothing to go back to yet');
      expect(last.hitTestable(), findsNothing, reason: 'off the screen');
      final start = tester.getTopLeft(first).dx;

      // Tapping it slides the chips along, and now there is a way back.
      await tester.tap(more);
      await tester.pumpAndSettle();
      expect(tester.getTopLeft(first).dx, lessThan(start - 100));
      expect(back, findsOneWidget);

      // On to the end: the last chip is in reach and the right arrow goes.
      for (var i = 0; i < 10 && more.evaluate().isNotEmpty; i++) {
        await tester.tap(more);
        await tester.pumpAndSettle();
      }
      expect(more, findsNothing);
      expect(last.hitTestable(), findsOneWidget);
      await tester.tap(last);
      await tester.pumpAndSettle();

      // And all the way back.
      for (var i = 0; i < 10 && back.evaluate().isNotEmpty; i++) {
        await tester.tap(back);
        await tester.pumpAndSettle();
      }
      expect(back, findsNothing);
      expect(tester.getTopLeft(first).dx, start);
      expect(more, findsOneWidget);
    });

    testWidgets('the wide website shows every chip, so it has none',
        (tester) async {
      Wide.onWeb = true;
      addTearDown(() => Wide.onWeb = false);
      tester.view.physicalSize = const Size(1440, 900);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);

      await tester.pumpWidget(TagAlongApp(repo: Repo()..signInAsDemoUser()));
      await tester.pumpAndSettle();
      expect(find.byKey(const ValueKey('chips-more')), findsNothing);
      expect(find.byKey(const ValueKey('chips-back')), findsNothing);
      expect(find.widgetWithText(PickChip, 'FRIENDS GOING').hitTestable(),
          findsOneWidget);
    });
  });

  group('when an outing is', () {
    testWidgets('one that is over is dimmed and says so', (tester) async {
      // Tall, so the end of the feed is on screen.
      tester.view.physicalSize = const Size(600, 6000);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);

      var now = DateTime(2026, 11, 18, 12);
      final repo = Repo(clock: () => now)..signInAsDemoUser();
      await repo.createOuting(OutingDraft()
        ..what = 'Quick lunch'
        ..category = Category.food
        ..placeName = 'Sproul Plaza'
        ..startsAt = now.add(const Duration(minutes: 30)));
      // Still going on at that point: it gave an end.
      await repo.createOuting(OutingDraft()
        ..what = 'Long lunch'
        ..category = Category.food
        ..placeName = 'Sproul Plaza'
        ..startsAt = now.add(const Duration(minutes: 30))
        ..endsAt = now.add(const Duration(hours: 3)));
      now = now.add(const Duration(minutes: 45));

      await tester.pumpWidget(TagAlongApp(repo: repo));
      await tester.pumpAndSettle();

      Finder cardOf(String what) => find.ancestor(
          of: find.text(what), matching: find.byType(OutingCardView));
      Finder scrimOn(Finder card) => find.descendant(
          of: card, matching: find.byKey(const ValueKey('ended-scrim')));

      expect(scrimOn(cardOf('Quick lunch')), findsOneWidget);
      expect(
        find.descendant(
            of: cardOf('Quick lunch'), matching: find.textContaining('Ended · ')),
        findsOneWidget,
      );
      // Started, but not over: no scrim, and it shows when it ends.
      expect(scrimOn(cardOf('Long lunch')), findsNothing);
      expect(
        find.descendant(
            of: cardOf('Long lunch'),
            matching: find.text('Today · 12:30 – 3:00 PM')),
        findsOneWidget,
      );
      // Nor is anything still to come.
      expect(scrimOn(find.byType(OutingCardView).first), findsNothing);
    });

    testWidgets('dates and times are picked in the app\'s own pop-ups',
        (tester) async {
      tester.view.physicalSize = const Size(600, 2400);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);

      // A Wednesday at noon.
      final repo = Repo(clock: () => DateTime(2026, 11, 18, 12))
        ..signInAsDemoUser();
      await tester.pumpWidget(TagAlongApp(repo: repo));
      await tester.pumpAndSettle();
      await tester.tap(find.byWidgetPredicate(
          (w) => w is AppIcon && w.icon == AppIcons.plus));
      await tester.pumpAndSettle();
      expect(find.text('New outing'), findsOneWidget);

      // A range of dates: Friday to Sunday.
      await tester.tap(find.byKey(const ValueKey('date-field')));
      await tester.pumpAndSettle();
      expect(find.text('Pick a date'), findsOneWidget);
      expect(find.byType(DatePickerDialog), findsNothing);
      await tester.tap(label('Several days'));
      await tester.pumpAndSettle();
      expect(find.text('Tap the first day'), findsOneWidget);
      await tester.tap(find.byKey(const ValueKey('day-11-20')));
      await tester.pump();
      expect(find.text('Fri, Nov 20 – tap the last day'), findsOneWidget);
      await tester.tap(find.byKey(const ValueKey('day-11-22')));
      await tester.pump();
      expect(find.text('Fri, Nov 20 – Sun, Nov 22'), findsOneWidget);
      await tester.tap(label('Done'));
      await tester.pumpAndSettle();
      expect(label('Dates'), findsOneWidget);
      expect(find.text('Fri, Nov 20 – Sun, Nov 22'), findsOneWidget);

      // An end time is optional: none until one is added.
      expect(find.text('Add a time'), findsOneWidget);
      await tester.tap(find.byKey(const ValueKey('end-time-field')));
      await tester.pumpAndSettle();
      expect(find.text('End time'), findsOneWidget);
      expect(find.byType(TimePickerDialog), findsNothing);
      // The hour and the minutes are typed.
      Finder box(String name) => find.descendant(
            of: find.byKey(ValueKey('$name-field')),
            matching: find.byType(EditableText),
          );
      String shown() =>
          tester.widget<Text>(find.byKey(const ValueKey('time-shown'))).data!;
      await tester.enterText(box('hour'), '9');
      await tester.enterText(box('minute'), '30');
      await tester.tap(label('PM'));
      await tester.pump();
      expect(shown(), '9:30 PM');
      // Something that isn't a time can't be confirmed.
      await tester.enterText(box('hour'), '13');
      await tester.pump();
      expect(shown(), contains('hour from 1 to 12'));
      await tester.tap(label('Done'));
      await tester.pumpAndSettle();
      expect(find.text('End time'), findsOneWidget, reason: 'still open');
      await tester.enterText(box('hour'), '9');
      await tester.enterText(box('minute'), '75');
      await tester.pump();
      expect(shown(), contains('minutes from 00 to 59'));
      await tester.enterText(box('minute'), '30');
      await tester.pump();
      await tester.tap(label('Done'));
      await tester.pumpAndSettle();
      expect(find.text('9:30 PM'), findsOneWidget);

      // It can be taken off again...
      await tester.tap(find.byKey(const ValueKey('end-time-field')));
      await tester.pumpAndSettle();
      await tester.tap(label('No end time'));
      await tester.pumpAndSettle();
      expect(find.text('Add a time'), findsOneWidget);
      // ...and put back.
      await tester.tap(find.byKey(const ValueKey('end-time-field')));
      await tester.pumpAndSettle();
      await tester.enterText(box('hour'), '5');
      await tester.enterText(box('minute'), '0');
      await tester.pump();
      await tester.tap(label('Done'));
      await tester.pumpAndSettle();

      // Post it: Friday 1 PM to Sunday 5 PM.
      final fields = find.byType(EditableText);
      await tester.enterText(fields.at(0), 'Camping trip');
      await tester.tap(find.widgetWithText(PickChip, 'TRIPS'));
      await tester.enterText(fields.at(1), 'Leaving from Unit 2');
      await tester.pumpAndSettle();
      await tester.tap(label('Post outing'));
      await tester.pumpAndSettle();

      final trip = repo.outings.firstWhere((o) => o.what == 'Camping trip');
      expect(trip.startsAt, DateTime(2026, 11, 20, 13));
      expect(trip.endsAt, DateTime(2026, 11, 22, 17));
      expect(trip.hasEndTime, isTrue);
      // Its page says so in full.
      expect(
          find.text('Fri, Nov 20 · 1:00 PM to Sun, Nov 22 · 5:00 PM'),
          findsOneWidget);
    });
  });

  group('the Friends page', () {
    Finder within(String key, Finder what) =>
        find.descendant(of: find.byKey(ValueKey(key)), matching: what);

    testWidgets('requests, friends, sent, friends\' outings and suggestions',
        (tester) async {
      // Tall, so the whole page is on screen.
      tester.view.physicalSize = const Size(600, 5000);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);

      final repo = Repo()..signInAsDemoUser();
      await tester.pumpWidget(TagAlongApp(repo: repo));
      await tester.pumpAndSettle();
      await tester.tap(label('Friends'));
      await tester.pumpAndSettle();

      // Requests, with what each person has in common with you.
      expect(find.text('Requests (2)'), findsOneWidget);
      expect(
          within('request-alex',
              find.text('3 mutual friends · Unit 2, Floor 4')),
          findsOneWidget);

      // Friends, each saying what they are up to.
      expect(find.text('Your friends (6)'), findsOneWidget);
      expect(within('friend-jordan', find.textContaining('Going to ')),
          findsOneWidget);
      expect(within('friend-jordan', label('View')), findsOneWidget);

      // Sent is at the bottom and folded away until tapped.
      expect(find.text('Sent (1)'), findsOneWidget);
      expect(find.byKey(const ValueKey('sent-dev')), findsNothing);
      await tester.tap(find.byKey(const ValueKey('sent-header')));
      await tester.pumpAndSettle();
      expect(within('sent-dev', label('Requested')), findsOneWidget);

      // On a phone the second column sits under the first: people you may
      // know, then the outings panel.
      final panel = find.byKey(const ValueKey('friends-outings'));
      final suggestions = find.byKey(const ValueKey('people-you-may-know'));
      expect(tester.getTopLeft(suggestions).dy,
          greaterThan(tester.getTopLeft(find.text('Sent (1)')).dy));
      expect(tester.getTopLeft(panel).dy,
          greaterThan(tester.getBottomLeft(suggestions).dy));
      expect(tester.getTopLeft(panel).dx,
          tester.getTopLeft(find.text('Requests (2)')).dx);

      // Accept one request and decline the other: both go at once.
      await tester.tap(within('request-alex', label('Accept')));
      await tester.pumpAndSettle();
      expect(find.text('Requests (1)'), findsOneWidget);
      expect(find.text('Your friends (7)'), findsOneWidget);
      await tester.tap(within('request-sam', label('Decline')));
      await tester.pumpAndSettle();
      expect(find.text('Requests (0)'), findsOneWidget);
      expect(find.text('No pending requests.'), findsOneWidget);
      expect(repo.friendStatus('sam'), FriendStatus.none);

      // Your friends are going to…: three outings, each with a button.
      final going = repo.friendsOutings;
      expect(going, hasLength(3));
      for (final item in going) {
        expect(find.byKey(ValueKey('tag-along-${item.outing.id}')),
            findsOneWidget);
      }
      final first = going.first.outing;
      await tester.tap(within(
          'tag-along-${first.id}',
          label(first.requiresApproval ? 'Ask to join' : 'Tag along')));
      await tester.pumpAndSettle();
      expect(find.byKey(ValueKey('tag-along-${first.id}')), findsNothing);
      expect([...first.memberIds, ...first.requestedIds], contains(repo.meId));

      // People you may know: add one, and they move to Sent.
      final suggested = repo.suggestions.first;
      expect(within('people-you-may-know', find.text(suggested.person.name)),
          findsOneWidget);
      expect(within('people-you-may-know', find.text(suggested.reason)),
          findsWidgets);
      await tester.tap(find.byKey(ValueKey('add-${suggested.person.id}')));
      await tester.pumpAndSettle();
      expect(find.byKey(ValueKey('add-${suggested.person.id}')), findsNothing);
      expect(find.text('Sent (2)'), findsOneWidget);

      // The link under the outings opens the feed with "Friends going" on.
      await tester.tap(find.textContaining('See all friends'));
      await tester.pumpAndSettle();
      expect(find.text('What\'s happening'), findsOneWidget);
      expect(
        tester
            .widget<Stamp>(find.descendant(
              of: find.widgetWithText(PickChip, 'FRIENDS GOING'),
              matching: find.byType(Stamp),
            ))
            .color,
        AppColors.secondary,
      );
    });

    testWidgets('with nothing to show, each section says so or steps aside',
        (tester) async {
      tester.view.physicalSize = const Size(600, 2000);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);

      // A new student: no friends, no requests, no groups.
      final repo = Repo(seed: false)..signIn('new.student@berkeley.edu');
      await repo.completeOnboarding(
          name: 'New Student', year: '1st year', major: '');
      await tester.pumpWidget(TagAlongApp(repo: repo));
      await tester.pumpAndSettle();
      await tester.tap(label('Friends'));
      await tester.pumpAndSettle();

      expect(find.text('Requests (0)'), findsOneWidget);
      expect(find.text('No pending requests.'), findsOneWidget);
      expect(find.text('Your friends (0)'), findsOneWidget);
      expect(find.textContaining('Search for a student above'), findsOneWidget);
      // No "Sent" at all, and nobody to suggest.
      expect(find.textContaining('Sent ('), findsNothing);
      expect(find.byKey(const ValueKey('people-you-may-know')), findsNothing);
      // The panel stays, with a way to get things going.
      expect(find.text('None of your friends have plans yet.'), findsOneWidget);
      await tester.tap(find.text('Post an outing →'));
      await tester.pumpAndSettle();
      expect(find.text('New outing'), findsOneWidget);
    });

    testWidgets('two columns on a laptop, with many in every section',
        (tester) async {
      Wide.onWeb = true;
      addTearDown(() => Wide.onWeb = false);
      tester.view.physicalSize = const Size(1440, 2400);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);

      // Five or more requests, friends and sent requests.
      final repo = Repo()..signInAsDemoUser();
      for (final id in ['maya', 'tessa', 'liam']) {
        repo.addFriendRequest(from: id, to: repo.meId);
      }
      for (var i = 0; i < 5; i++) {
        repo.addPerson(Person(id: 'asked$i', name: 'Asked Person $i'));
        repo.addFriendRequest(from: repo.meId, to: 'asked$i');
      }
      await tester.pumpWidget(TagAlongApp(repo: repo));
      await tester.pumpAndSettle();
      await tester.tap(
          find.descendant(of: find.byType(SideNav), matching: label('Friends')));
      await tester.pumpAndSettle();

      expect(find.text('Requests (5)'), findsOneWidget);
      expect(find.text('Your friends (6)'), findsOneWidget);
      expect(find.text('Sent (6)'), findsOneWidget);
      await tester.tap(find.byKey(const ValueKey('sent-header')));
      await tester.pumpAndSettle();
      expect(find.byKey(const ValueKey('sent-asked4')), findsOneWidget);

      // The second column is beside the lists, not under them: people you
      // may know at the top, the outings panel under it.
      final requests = tester.getTopLeft(find.text('Requests (5)'));
      final panel = find.byKey(const ValueKey('friends-outings'));
      final suggestions = find.byKey(const ValueKey('people-you-may-know'));
      expect(tester.getTopLeft(suggestions).dx, greaterThan(requests.dx + 500));
      expect(tester.getTopLeft(suggestions).dy, closeTo(requests.dy, 4));
      expect(tester.getTopLeft(panel).dx, tester.getTopLeft(suggestions).dx);
      expect(tester.getTopLeft(panel).dy,
          greaterThan(tester.getBottomLeft(suggestions).dy));
      // The page uses the window: its 40 px margins and nothing narrower.
      // (1440 wide, less the 248 px menu and the two margins.)
      const page = 1440 - 248 - 40 - 40.0;
      final pageLeft = requests.dx;
      final pageRight = tester.getTopRight(panel).dx;
      expect(pageRight - pageLeft, closeTo(page, 1));
      expect(tester.getSize(panel).width, closeTo((page - 40) * 2 / 5, 1));
      // Friends are two across.
      final friends = find.byWidgetPredicate((w) =>
          w.key is ValueKey<String> &&
          (w.key! as ValueKey<String>).value.startsWith('friend-'));
      expect(friends, findsNWidgets(6));
      expect(tester.getTopLeft(friends.at(1)).dy,
          tester.getTopLeft(friends.at(0)).dy);
      expect(tester.getTopLeft(friends.at(2)).dy,
          greaterThan(tester.getTopLeft(friends.at(0)).dy));
      // The search box runs the full width of the page.
      expect(tester.getSize(find.byType(EditableText)).width, greaterThan(900));
    });

    testWidgets('a single friend takes the whole row, with no gap beside it',
        (tester) async {
      Wide.onWeb = true;
      addTearDown(() => Wide.onWeb = false);
      tester.view.physicalSize = const Size(1440, 1600);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);

      final repo = Repo()..signInAsDemoUser();
      for (final friend in repo.myFriends.skip(1).toList()) {
        await repo.removeFriend(friend.id);
      }
      expect(repo.myFriends, hasLength(1));
      await tester.pumpWidget(TagAlongApp(repo: repo));
      await tester.pumpAndSettle();
      await tester.tap(
          find.descendant(of: find.byType(SideNav), matching: label('Friends')));
      await tester.pumpAndSettle();

      // The main column is three fifths of the page (see the test above).
      const column = (1440 - 248 - 40 - 40.0 - 40) * 3 / 5;
      final friend = find.byKey(ValueKey('friend-${repo.myFriends.single.id}'));
      expect(tester.getSize(friend).width, closeTo(column, 1));
      // And it reaches the side column, 40 px away.
      final side = find.byKey(const ValueKey('friends-outings'));
      expect(tester.getTopLeft(side).dx - tester.getTopRight(friend).dx,
          closeTo(40, 1));
    });

    testWidgets('buttons are tall enough for a finger', (tester) async {
      tester.view.physicalSize = const Size(600, 5000);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);

      final repo = Repo()..signInAsDemoUser();
      await tester.pumpWidget(TagAlongApp(repo: repo));
      await tester.pumpAndSettle();
      await tester.tap(label('Friends'));
      await tester.pumpAndSettle();

      double heightOf(Finder text) => tester
          .getSize(find.ancestor(of: text, matching: find.byType(Stamp)).first)
          .height;
      expect(heightOf(within('request-alex', label('Accept'))), 44);
      expect(heightOf(within('request-alex', label('Decline'))), 44);
      expect(heightOf(within('people-you-may-know', label('+ Add')).first), 44);
      final first = repo.friendsOutings.first.outing;
      expect(
          heightOf(within('tag-along-${first.id}',
              label(first.requiresApproval ? 'Ask to join' : 'Tag along'))),
          44);
      expect(tester.getSize(find.byKey(const ValueKey('sent-header'))).height,
          greaterThanOrEqualTo(44));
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
      for (final page in ['Groups', 'Friends', 'Profile']) {
        await tester.tap(find.descendant(
            of: find.byType(SideNav), matching: label(page)));
        await tester.pumpAndSettle();
        expect(find.byType(SideNav), findsOneWidget, reason: page);
      }
      // Notifications aren't in the menu: they are the bell on the feed, as
      // on a phone.
      expect(
          find.descendant(
              of: find.byType(SideNav), matching: label('Notifications')),
          findsNothing);
      await tester.tap(
          find.descendant(of: find.byType(SideNav), matching: label('Feed')));
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const ValueKey('notifications-bell')));
      await tester.pumpAndSettle();
      expect(find.text('Notifications'), findsOneWidget);
      expect(find.textContaining('invited you'), findsWidgets);
      expect(find.byType(SideNav), findsOneWidget);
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

      // In a narrower window the headline shrinks to stay on its two lines
      // (it used to break in the middle of "somewhere"), inside its half.
      final headline = find.byKey(const ValueKey('sign-in-headline'));
      final lines = tester.getSize(headline).height;
      tester.view.physicalSize = const Size(920, 700);
      await tester.pumpAndSettle();
      expect(tester.getSize(headline).height, lines,
          reason: 'still two lines, not three');
      expect(tester.getRect(headline).right, lessThan(460));
    });

    testWidgets('a mid-size window gets icons for the menu and no side map',
        (tester) async {
      Wide.onWeb = true;
      addTearDown(() => Wide.onWeb = false);
      tester.view.physicalSize = const Size(800, 900);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);

      await tester.pumpWidget(TagAlongApp(repo: Repo()..signInAsDemoUser()));
      await tester.pumpAndSettle();

      // The menu is a narrow strip: icons, no names.
      expect(tester.getSize(find.byType(SideNav)).width, 76);
      expect(
          find.descendant(of: find.byType(SideNav), matching: label('Groups')),
          findsNothing);
      expect(find.byType(BottomNav), findsNothing);
      // No room for the map beside the list, so the cards (two across
      // here) fill the rest of the window.
      expect(find.byKey(const ValueKey('feed-map')), findsNothing);
      final cards = find.byType(OutingCardView);
      expect(tester.getTopLeft(cards.at(1)).dy, tester.getTopLeft(cards.at(0)).dy);
      expect(tester.getTopRight(cards.at(1)).dx, greaterThan(740));

      // Every page opens from the strip, with nothing cut off or spilling.
      expect(find.byTooltip('Notifications'), findsNothing);
      expect(find.byKey(const ValueKey('notifications-bell')), findsOneWidget);
      for (final page in ['Groups', 'Friends', 'Profile', 'Settings']) {
        await tester.tap(find.byTooltip(page));
        await tester.pumpAndSettle();
        expect(find.byType(SideNav), findsOneWidget, reason: page);
      }
      expect(find.text('Social handles'), findsOneWidget);
      await tester.tap(find.byKey(const ValueKey('rail-post')));
      await tester.pumpAndSettle();
      expect(find.text('New outing'), findsOneWidget);
    });

    testWidgets('a little wider, and the map fits beside the list',
        (tester) async {
      Wide.onWeb = true;
      addTearDown(() => Wide.onWeb = false);
      tester.view.physicalSize = const Size(1000, 700);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);

      await tester.pumpWidget(TagAlongApp(repo: Repo()..signInAsDemoUser()));
      await tester.pumpAndSettle();
      expect(tester.getSize(find.byType(SideNav)).width, 76);
      expect(find.byKey(const ValueKey('feed-map')), findsOneWidget);
      expect(
          tester.getTopRight(find.byKey(const ValueKey('feed-map'))).dx, 1000);
    });

    testWidgets('a short window scrolls instead of cutting things off',
        (tester) async {
      Wide.onWeb = true;
      addTearDown(() => Wide.onWeb = false);
      tester.view.physicalSize = const Size(700, 380);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);

      // Layout errors (anything too big for its space) fail the test.
      await tester.pumpWidget(TagAlongApp(repo: Repo()..signInAsDemoUser()));
      await tester.pumpAndSettle();
      expect(find.byType(SideNav), findsOneWidget);
      // The menu is taller than the window, so it scrolls to its last item.
      await tester.ensureVisible(find.byTooltip('Settings'));
      await tester.pumpAndSettle();
      await tester.tap(find.byTooltip('Settings'));
      await tester.pumpAndSettle();
      expect(find.text('Settings'), findsOneWidget);
      await tester.ensureVisible(find.byKey(const ValueKey('rail-post')));
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const ValueKey('rail-post')));
      await tester.pumpAndSettle();
      // So does the form, and the date pop-up, which is taller than this
      // window.
      await tester.ensureVisible(find.byKey(const ValueKey('date-field')));
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const ValueKey('date-field')));
      await tester.pumpAndSettle();
      expect(find.text('Pick a date'), findsOneWidget);
      await tester.ensureVisible(label('Done'));
      await tester.pumpAndSettle();
      await tester.tap(label('Done'));
      await tester.pumpAndSettle();
      expect(find.text('Pick a date'), findsNothing);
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
      // It fills the window: no empty bars beside it.
      expect(tester.getSize(find.byType(BottomNav)).width, 500);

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

  group('the website in a window narrower than a phone', () {
    // What the page is told the window measures, and where it is drawn.
    Future<(Size told, Size laidOut, Rect shown)> pageIn(
        WidgetTester tester, Size window) async {
      tester.view.physicalSize = window;
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);
      late Size told;
      await tester.pumpWidget(ShrinkToFit(
        child: Builder(builder: (context) {
          told = MediaQuery.sizeOf(context);
          return const SizedBox.expand(key: ValueKey('page'));
        }),
      ));
      final page = find.byKey(const ValueKey('page'));
      return (told, tester.getSize(page), tester.getRect(page));
    }

    testWidgets('is laid out 360 px wide and drawn smaller, to scale',
        (tester) async {
      Wide.onWeb = true;
      addTearDown(() => Wide.onWeb = false);

      // Two thirds of 360: the page is half as tall again as the window,
      // and shown at two thirds of its size, filling the window exactly.
      final (told, laidOut, shown) = await pageIn(tester, const Size(240, 600));
      expect(told, const Size(360, 900));
      expect(laidOut, const Size(360, 900));
      expect(shown.left, moreOrLessEquals(0));
      expect(shown.top, moreOrLessEquals(0));
      expect(shown.width, moreOrLessEquals(240));
      expect(shown.height, moreOrLessEquals(600));
    });

    testWidgets('from 360 px up, and in the phone app, nothing is scaled',
        (tester) async {
      addTearDown(() => Wide.onWeb = false);

      Wide.onWeb = true;
      var (told, laidOut, shown) = await pageIn(tester, const Size(360, 600));
      expect(told, const Size(360, 600));
      expect(laidOut, const Size(360, 600));
      expect(shown, const Rect.fromLTWH(0, 0, 360, 600));
      expect(find.byType(FittedBox), findsNothing);

      // The phone app on a very small screen keeps its own layout.
      Wide.onWeb = false;
      (told, laidOut, shown) = await pageIn(tester, const Size(240, 600));
      expect(told, const Size(240, 600));
      expect(laidOut, const Size(240, 600));
      expect(find.byType(FittedBox), findsNothing);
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
