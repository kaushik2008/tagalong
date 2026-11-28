// The website in narrow windows: every page, at phone widths and below.
//
// The other widget tests measure text with Flutter's test font, whose
// letters are all as wide as they are tall, so nothing would fit a phone
// screen there. These tests need real letter widths. The app's own fonts
// (Inter and Fraunces) are fetched when the app runs and are not on disk,
// so Verdana and Georgia stand in for them: both ship with Windows and both
// are a little wider, which makes this check stricter than the real page.
// On a computer without those two fonts the tests are skipped.
import 'dart:io';

import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:tagalong_app/data/repo.dart';
import 'package:tagalong_app/main.dart';
import 'package:tagalong_app/widgets/bottom_nav.dart';
import 'package:tagalong_app/widgets/wide.dart';

const _fonts = 'C:/Windows/Fonts';
final _haveFonts = [
  'verdana.ttf',
  'verdanab.ttf',
  'georgia.ttf',
  'georgiab.ttf',
  'georgiai.ttf',
  'georgiaz.ttf',
].every((name) => File('$_fonts/$name').existsSync());

/// Registers the stand-in fonts under the names google_fonts gives each
/// weight and style of the real ones ("Inter_600", "Fraunces_600italic").
Future<void> _loadStandInFonts() async {
  Future<void> family(String name, String file) async {
    final bytes = await File('$_fonts/$file').readAsBytes();
    final loader = FontLoader(name)
      ..addFont(Future.value(ByteData.sublistView(bytes)));
    await loader.load();
  }

  const weights = ['100', '200', '300', 'regular', '500', '600', '700', '800', '900'];
  for (final weight in weights) {
    final bold = const ['600', '700', '800', '900'].contains(weight);
    final italic = weight == 'regular' ? 'italic' : '${weight}italic';
    await family('Inter_$weight', bold ? 'verdanab.ttf' : 'verdana.ttf');
    await family('Inter_$italic', bold ? 'verdanab.ttf' : 'verdana.ttf');
    await family('Fraunces_$weight', bold ? 'georgiab.ttf' : 'georgia.ttf');
    await family('Fraunces_$italic', bold ? 'georgiaz.ttf' : 'georgiai.ttf');
  }
  await family('Inter', 'verdana.ttf');
  await family('Fraunces', 'georgiab.ttf');
}

/// Opens every page, and the pop-ups on the form, in a window [width] px
/// wide. Gives back what did not fit: one line for each thing that was too
/// big for its space, with the page it was on.
Future<Set<String>> _everyPage(WidgetTester tester, double width) async {
  tester.view.physicalSize = Size(width, 700);
  tester.view.devicePixelRatio = 1;

  final problems = <String>{};
  var page = '/';
  final report = FlutterError.onError;
  FlutterError.onError = (details) {
    final lines = details.toString().split('\n');
    final what = lines.firstWhere((l) => l.contains('overflowed'),
        orElse: () => lines.firstWhere((l) => l.trim().isNotEmpty));
    final where =
        lines.firstWhere((l) => l.contains('file:///'), orElse: () => '');
    problems.add('$page: ${what.trim()} '
        '(${where.replaceAll(RegExp(r'.*tagalong_app/'), '').trim()})');
  };

  final repo = Repo()..signInAsDemoUser();
  await tester.pumpWidget(TagAlongApp(key: UniqueKey(), repo: repo));
  await tester.pumpAndSettle();

  Future<void> go(String path) async {
    page = path;
    GoRouter.of(tester.element(find.byType(Navigator).first)).go(path);
    await tester.pumpAndSettle();
  }

  Future<void> tap(Finder target, String name) async {
    if (target.evaluate().isEmpty) {
      problems.add('$page: could not find $name');
      return;
    }
    await tester.ensureVisible(target.first);
    await tester.pumpAndSettle();
    await tester.tap(target.first, warnIfMissed: false);
    await tester.pumpAndSettle();
  }

  Future<void> tapLabel(String text) => tap(find.text(text), '"$text"');
  Future<void> tapKey(String key) => tap(find.byKey(ValueKey(key)), key);

  // The feed, on both tabs, and the list of past outings.
  await tapLabel('FRIENDS & GROUPS');
  await tapLabel('PAST');
  await tapLabel('EXPLORE');
  await tapLabel('PAST');

  await go('/map');
  await go('/groups');
  for (final group in repo.myGroups) {
    await go('/groups/${group.id}');
  }
  await go('/friends');
  await go('/me');
  for (final friend in repo.myFriends.take(3)) {
    await go('/people/${friend.id}');
  }
  for (final outing in List.of(repo.outings)) {
    await go('/outings/${outing.id}');
  }
  final mine = repo.outings.where((o) => o.hostId == repo.meId);
  for (final outing in mine.take(2).toList()) {
    await go('/outings/${outing.id}/edit');
  }
  await go('/settings');
  await go('/notifications');

  // The form, with its date and time pop-ups.
  await go('/new');
  page = '/new, date pop-up';
  await tapKey('date-field');
  await tapLabel('SEVERAL DAYS');
  await tapLabel('DONE');
  page = '/new, start time pop-up';
  await tapKey('start-time-field');
  await tapLabel('DONE');
  page = '/new, end time pop-up';
  await tapKey('end-time-field');
  await tapLabel('DONE');

  // Signed out: the sign-in page.
  page = '/login';
  await tester.pumpWidget(TagAlongApp(key: UniqueKey(), repo: Repo()));
  await tester.pumpAndSettle();

  FlutterError.onError = report;
  return problems;
}

void main() {
  setUpAll(() async {
    // Tests run offline, so don't try to download the fonts.
    GoogleFonts.config.allowRuntimeFetching = false;
    if (_haveFonts) await _loadStandInFonts();
  });

  setUp(() => Wide.onWeb = true);
  tearDown(() => Wide.onWeb = false);

  final skip = _haveFonts ? null : 'needs Verdana and Georgia in $_fonts';

  // From the narrowest phone layout up to where the side menu takes over.
  for (final width in [360.0, 412.0, 500.0, 639.0]) {
    testWidgets('every page fits a window ${width.round()} px wide',
        (tester) async {
      addTearDown(tester.view.reset);
      expect(await _everyPage(tester, width), isEmpty);
    }, skip: skip != null);
  }

  // Narrower than any phone layout: the same pages, drawn smaller.
  for (final width in [320.0, 240.0, 160.0]) {
    testWidgets(
        'a window ${width.round()} px wide gets every page whole, only smaller',
        (tester) async {
      addTearDown(tester.view.reset);
      expect(await _everyPage(tester, width), isEmpty);

      await tester.pumpWidget(
          TagAlongApp(key: UniqueKey(), repo: Repo()..signInAsDemoUser()));
      await tester.pumpAndSettle();
      final tabs = find.byType(BottomNav);
      // Laid out as it is at 360 px...
      expect(tester.getSize(tabs).width, Wide.narrowest);
      // ...and drawn across exactly the window, the bar at its bottom edge.
      final shown = tester.getRect(tabs);
      expect(shown.left, moreOrLessEquals(0, epsilon: 0.01));
      expect(shown.right, moreOrLessEquals(width, epsilon: 0.01));
      expect(shown.bottom, moreOrLessEquals(700, epsilon: 0.01));

      // Taps still land where things are drawn.
      await tester.tap(find.text('FRIENDS'));
      await tester.pumpAndSettle();
      expect(find.text('Friends'), findsWidgets);
    }, skip: skip != null);
  }
}
