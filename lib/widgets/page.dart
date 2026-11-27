import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../theme.dart';
import 'app_icon.dart';
import 'wide.dart';

/// Go back, or to the feed when there is nothing to go back to
/// (a link opened directly in the browser).
void goBack(BuildContext context) {
  if (context.canPop()) {
    context.pop();
  } else {
    context.go('/');
  }
}

/// The scrolling body every screen shares: the cream background, 20 px side
/// margins, 8 px on top, 28 px at the bottom and a fixed [gap] between
/// sections.
///
/// That is the phone layout. When the website is wide (see [Wide]), the
/// page fills the window: a [Tiles] run spreads into a grid, and where
/// there is room for two columns the first child stays across the top as
/// the page's heading while children wrapped in [Aside] move to a side
/// column. In a narrower window, and on a page with no [Aside] children,
/// it is one column in the order written.
class AppPage extends StatelessWidget {
  const AppPage({
    super.key,
    required this.children,
    this.gap = 16,
    this.bottomBar,
    this.asideFirst = false,
    this.mainFlex = 3,
    this.asideFlex = 2,
    this.maxWidth = maxWideWidth,
  });

  final List<Widget> children;
  final double gap;

  /// Pinned under the scrolling content (the Join bar on an outing).
  final Widget? bottomBar;

  /// Wide only: put the side column on the left (a profile's details).
  final bool asideFirst;

  /// Wide only: how the width is shared between the two columns.
  final int mainFlex;
  final int asideFlex;

  /// Wide only: as wide as the page's content gets.
  final double maxWidth;

  /// As wide as a page's content gets, so lines stay readable on very large
  /// monitors. Laptop screens are narrower than this and are filled.
  static const maxWideWidth = 1440.0;

  @override
  Widget build(BuildContext context) {
    if (Wide.of(context)) return _wide(context);

    // On a phone the markers mean nothing: one list, in the order written.
    final items = <Widget>[];
    for (var child in children) {
      if (child is Aside) child = child.child;
      if (child is Tiles) {
        items.addAll(child.children);
      } else {
        items.add(child);
      }
    }
    return Scaffold(
      backgroundColor: AppColors.background,
      bottomNavigationBar: bottomBar,
      body: SafeArea(
        bottom: false,
        child: ListView.separated(
          // The bottom leaves room for the last card's shadow.
          padding: const EdgeInsets.only(top: 8, bottom: 28),
          itemCount: items.length,
          separatorBuilder: (_, _) => SizedBox(height: gap),
          itemBuilder: (_, i) {
            final child = items[i];
            if (child is FullBleed) return child;
            return Padding(
              padding: const EdgeInsets.symmetric(horizontal: 20),
              child: child,
            );
          },
        ),
      ),
    );
  }

  Widget _wide(BuildContext context) {
    final twoColumns = Wide.columns(context);
    final gutter = Wide.gutter(context);
    final main = <Widget>[];
    final side = <Widget>[];
    for (final child in children.skip(1)) {
      if (child is Aside) {
        // Without room for a side column it stays where it is in the list.
        (twoColumns ? side : main).add(child.child);
      } else {
        main.add(child);
      }
    }
    Widget column(List<Widget> items) => Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            for (var i = 0; i < items.length; i++) ...[
              if (i > 0) SizedBox(height: gap),
              items[i],
            ],
          ],
        );
    final mainColumn = Expanded(flex: mainFlex, child: column(main));
    final sideColumn = Expanded(flex: asideFlex, child: column(side));

    return Scaffold(
      backgroundColor: AppColors.background,
      bottomNavigationBar: bottomBar,
      body: SafeArea(
        bottom: false,
        child: SingleChildScrollView(
          padding: EdgeInsets.fromLTRB(gutter, 28, gutter, 48),
          child: Align(
            alignment: Alignment.topCenter,
            child: ConstrainedBox(
              constraints: BoxConstraints(maxWidth: maxWidth),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  if (children.isNotEmpty) children.first,
                  const SizedBox(height: 24),
                  if (side.isEmpty)
                    column(main)
                  else
                    Row(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: asideFirst
                          ? [sideColumn, const SizedBox(width: 40), mainColumn]
                          : [mainColumn, const SizedBox(width: 40), sideColumn],
                    ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}

/// Marks an [AppPage] child that should run edge to edge (chip scrollers).
class FullBleed extends StatelessWidget {
  const FullBleed({super.key, required this.child});
  final Widget child;

  @override
  Widget build(BuildContext context) => child;
}

/// Back arrow, title and an optional action on the right.
class TopBar extends StatelessWidget {
  const TopBar({super.key, required this.title, this.action, this.showBack = true});

  final String title;
  final Widget? action;
  final bool showBack;

  @override
  Widget build(BuildContext context) {
    return Row(
      children: [
        if (showBack)
          Semantics(
            button: true,
            label: 'Back',
            child: GestureDetector(
              behavior: HitTestBehavior.opaque,
              onTap: () => goBack(context),
              // A comfortable target around a small arrow.
              child: const Padding(
                padding: EdgeInsets.fromLTRB(0, 6, 10, 6),
                child: AppIcon(AppIcons.chevronLeft),
              ),
            ),
          ),
        Expanded(
          child: Text(
            title,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: AppText.topBar,
          ),
        ),
        ?action,
      ],
    );
  }
}

/// A screen's big title on a root page ("Friends", "Groups"), with the last
/// word in italics when there is more than one.
class PageTitle extends StatelessWidget {
  const PageTitle(this.text, {super.key});
  final String text;

  @override
  Widget build(BuildContext context) => Flourish(text, style: AppText.h1);
}

/// Grey line shown where a list would be when it has nothing in it.
class EmptyNote extends StatelessWidget {
  const EmptyNote(this.text, {super.key});
  final String text;

  @override
  Widget build(BuildContext context) => Padding(
        padding: const EdgeInsets.symmetric(vertical: 12),
        child: Text(text, style: AppText.small),
      );
}
