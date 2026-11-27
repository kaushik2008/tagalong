import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../theme.dart';
import 'app_icon.dart';

/// Go back, or to the feed when there is nothing to go back to
/// (a link opened directly in the browser).
void goBack(BuildContext context) {
  if (context.canPop()) {
    context.pop();
  } else {
    context.go('/');
  }
}

/// The scrolling body every screen shares: 20 px side margins, 8 px on top,
/// 24 px at the bottom and a fixed [gap] between sections.
class AppPage extends StatelessWidget {
  const AppPage({
    super.key,
    required this.children,
    this.gap = 16,
    this.bottomBar,
  });

  final List<Widget> children;
  final double gap;

  /// Pinned under the scrolling content (the Join bar on an outing).
  final Widget? bottomBar;

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: AppColors.page,
      bottomNavigationBar: bottomBar,
      body: SafeArea(
        bottom: false,
        child: ListView.separated(
          padding: const EdgeInsets.only(top: 8, bottom: 24),
          itemCount: children.length,
          separatorBuilder: (_, _) => SizedBox(height: gap),
          itemBuilder: (_, i) {
            final child = children[i];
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
}

/// Marks an [AppPage] child that should run edge to edge (chip scrollers).
class FullBleed extends StatelessWidget {
  const FullBleed({super.key, required this.child});
  final Widget child;

  @override
  Widget build(BuildContext context) => child;
}

/// Back chevron, title and an optional action on the right.
class TopBar extends StatelessWidget {
  const TopBar({super.key, required this.title, this.action, this.showBack = true});

  final String title;
  final Widget? action;
  final bool showBack;

  @override
  Widget build(BuildContext context) {
    return Row(
      children: [
        if (showBack) ...[
          InkWell(
            onTap: () => goBack(context),
            borderRadius: BorderRadius.circular(12),
            child: const AppIcon(AppIcons.chevronLeft),
          ),
          const SizedBox(width: 8),
        ],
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
