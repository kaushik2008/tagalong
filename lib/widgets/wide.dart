import 'package:flutter/foundation.dart';
import 'package:flutter/widgets.dart';

/// "Wide" means the website in a laptop-sized window. There the screens
/// spread out: a side menu instead of the bottom tabs, and columns instead
/// of one long list.
///
/// The phone app is never wide, and neither is the website on a phone or in
/// a narrow window: those keep the phone layout exactly as it is.
abstract final class Wide {
  /// True on the website. A variable so tests can try the wide layout.
  static bool onWeb = kIsWeb;

  /// The window width where the wide layout starts.
  static const minWidth = 900.0;

  static bool of(BuildContext context) =>
      onWeb && MediaQuery.sizeOf(context).width >= minWidth;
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
  });

  final List<Widget> children;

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
        final columns =
            ((width + gap) / (minWidth + gap)).floor().clamp(1, maxColumns);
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
