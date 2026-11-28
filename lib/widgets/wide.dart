import 'package:flutter/foundation.dart';
import 'package:flutter/widgets.dart';

/// How the website fits the window it is in. "Wide" means the website in a
/// window too wide for the phone layout; there the screens spread out in
/// steps, each taken only when there is room for it:
///
///   under 360 px    the phone layout as it is at 360, drawn smaller to fit
///                   (see [ShrinkToFit])
///   under 640       the phone layout, filling the window
///   640 and up      [of]: a narrow strip of icons replaces the bottom tabs,
///                   and lists become grids as wide as they fit
///   836 and up      [columns]: pages split into two columns
///   936 and up      [mapBeside]: the feed shows the map beside the list
///   1180 and up     [fullNav]: the icon strip becomes the full side menu
///
/// (The last three are measured on the room left beside the menu.)
///
/// The phone app is never wide: it keeps the phone layout on any screen.
abstract final class Wide {
  /// True on the website. A variable so tests can try the wide layouts.
  static bool onWeb = kIsWeb;

  /// The window width where the phone layout gives way.
  static const minWidth = 640.0;

  /// The narrowest the phone layout is laid out. With less room than this
  /// its titles and labels start to be cut short, so a narrower window gets
  /// the page at this width, scaled down (see [ShrinkToFit]).
  static const narrowest = 360.0;

  /// The window width where the side menu shows its labels.
  static const fullNavWidth = 1180.0;

  static double _window(BuildContext context) =>
      MediaQuery.sizeOf(context).width;

  static bool of(BuildContext context) =>
      onWeb && _window(context) >= minWidth;

  /// The side menu with its labels, as opposed to the strip of icons.
  static bool fullNav(BuildContext context) =>
      onWeb && _window(context) >= fullNavWidth;

  /// How wide the side menu is at this window size.
  static double navWidth(BuildContext context) => fullNav(context) ? 248 : 76;

  /// The width left for the page beside the menu.
  static double room(BuildContext context) =>
      _window(context) - navWidth(context);

  /// Enough room for a page's main and side columns next to each other.
  static bool columns(BuildContext context) =>
      of(context) && room(context) >= 760;

  /// Enough room for the map beside the feed's list.
  static bool mapBeside(BuildContext context) =>
      of(context) && room(context) >= 860;

  /// The margin at the left and right of a page.
  static double gutter(BuildContext context) =>
      room(context) >= 900 ? 40 : 24;
}

/// Keeps the website whole in a window narrower than a phone.
///
/// Squeezed into less than [Wide.narrowest], the phone layout runs out of
/// room: the page title, the tabs and the lines on a card are cut short. So
/// in a narrower window the page is laid out as if the window were that
/// wide, and then drawn smaller, to scale, so that it fits. Everything stays
/// in proportion and nothing is cut off, however narrow the window gets.
///
/// Wider windows are left alone, and so is the phone app.
class ShrinkToFit extends StatelessWidget {
  const ShrinkToFit({super.key, required this.child});

  final Widget child;

  @override
  Widget build(BuildContext context) {
    final media = MediaQuery.of(context);
    final window = media.size;
    if (!Wide.onWeb || window.width <= 0 || window.width >= Wide.narrowest) {
      return child;
    }
    final scale = window.width / Wide.narrowest;
    // What the page measures before it is drawn smaller: as wide as the
    // narrowest phone layout, and taller by the same ratio, so that once
    // scaled it fills the window exactly.
    final page = Size(Wide.narrowest, window.height / scale);
    return SizedBox.fromSize(
      size: window,
      child: FittedBox(
        fit: BoxFit.fill,
        child: SizedBox.fromSize(
          size: page,
          // The page asks how big the window is (for its layout, and to
          // keep clear of the keyboard). Answer in its own measurements.
          child: MediaQuery(
            data: media.copyWith(
              size: page,
              padding: media.padding / scale,
              viewPadding: media.viewPadding / scale,
              viewInsets: media.viewInsets / scale,
            ),
            child: child,
          ),
        ),
      ),
    );
  }
}

/// Marks a child of an AppPage that moves to the side column when the page
/// is wide. On a phone it changes nothing: the child stays where it is in
/// the list.
class Aside extends StatelessWidget {
  const Aside({super.key, required this.child});

  final Widget child;

  @override
  Widget build(BuildContext context) => child;
}

/// A run of cards or rows.
///
/// On a phone they sit one under another, exactly as if they were listed in
/// the page one by one. When the page is wide they are laid out side by
/// side, in as many columns as fit (up to [maxColumns]).
class Tiles extends StatelessWidget {
  const Tiles(
    this.children, {
    super.key,
    this.minWidth = 300,
    this.maxColumns = 3,
    this.gap = 16,
    this.fill = false,
  });

  final List<Widget> children;

  /// With fewer tiles than columns, let them share the whole width (one
  /// tile is as wide as the row) instead of leaving empty columns beside
  /// them.
  final bool fill;

  /// The narrowest a tile may get before a column is dropped.
  final double minWidth;
  final int maxColumns;
  final double gap;

  @override
  Widget build(BuildContext context) {
    if (children.isEmpty) return const SizedBox.shrink();
    if (!Wide.of(context)) {
      return Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          for (var i = 0; i < children.length; i++) ...[
            if (i > 0) SizedBox(height: gap),
            children[i],
          ],
        ],
      );
    }
    return LayoutBuilder(
      builder: (context, constraints) {
        final width = constraints.maxWidth;
        var columns =
            ((width + gap) / (minWidth + gap)).floor().clamp(1, maxColumns);
        if (fill && children.length < columns) columns = children.length;
        // Rounded down a hair, so the last tile never wraps by a fraction.
        final tile = ((width - gap * (columns - 1)) / columns).floorToDouble();
        return Wrap(
          spacing: gap,
          runSpacing: gap,
          children: [
            for (final child in children) SizedBox(width: tile, child: child),
          ],
        );
      },
    );
  }
}
