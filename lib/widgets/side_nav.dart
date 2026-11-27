import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../data/repo_scope.dart';
import '../theme.dart';
import 'app_icon.dart';
import 'bottom_nav.dart';
import 'buttons.dart';
import 'stamp.dart';
import 'wide.dart';

/// Around the tab screens (feed, groups, friends, profile): the bottom tabs
/// on a phone, the side menu when the website is wide.
class ShellFrame extends StatelessWidget {
  const ShellFrame({super.key, required this.location, required this.child});

  /// The current route path, e.g. "/groups/unit2".
  final String location;
  final Widget child;

  @override
  Widget build(BuildContext context) {
    if (Wide.of(context)) return WideFrame(location: location, child: child);
    return Scaffold(
      body: child,
      bottomNavigationBar: BottomNav(location: location),
    );
  }
}

/// Around every signed-in page: the side menu when the website is wide.
/// On a phone it adds nothing.
class WideFrame extends StatelessWidget {
  const WideFrame({super.key, required this.location, required this.child});

  final String location;
  final Widget child;

  @override
  Widget build(BuildContext context) {
    if (!Wide.of(context)) return child;
    return ColoredBox(
      color: AppColors.background,
      child: Row(
        children: [
          SideNav(location: location),
          Expanded(child: child),
        ],
      ),
    );
  }
}

/// The website's menu: the same places as the bottom tabs, plus
/// notifications and settings, with the gold Post button at the top.
///
/// In a large window it shows each place's name. In a smaller one it is a
/// narrow strip of icons (the names appear when the mouse rests on one), so
/// the page keeps most of the width. See [Wide.fullNav].
class SideNav extends StatelessWidget {
  const SideNav({super.key, required this.location});

  final String location;

  @override
  Widget build(BuildContext context) {
    final repo = RepoScope.of(context);
    final full = Wide.fullNav(context);
    final onFeed = location == '/' ||
        location.startsWith('/map') ||
        location.startsWith('/outings') ||
        location == '/new';

    Widget item({
      Key? key,
      required AppIconData icon,
      required AppIconData activeIcon,
      required String label,
      required bool active,
      required String goTo,
      bool showDot = false,
    }) =>
        _SideItem(
          key: key,
          icon: icon,
          activeIcon: activeIcon,
          label: label,
          active: active,
          showLabel: full,
          showDot: showDot,
          onTap: () => context.go(goTo),
        );

    final logo = Container(
      width: 40,
      height: 40,
      alignment: Alignment.center,
      decoration: BoxDecoration(
        color: AppColors.secondary,
        borderRadius: BorderRadius.circular(12),
      ),
      child: Text(
        'TA',
        style: AppText.h2.copyWith(fontSize: 17, color: AppColors.primary),
      ),
    );

    final top = <Widget>[
      GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTap: () => context.go('/'),
        child: !full
            ? Center(child: logo)
            : Row(
                children: [
                  logo,
                  const SizedBox(width: 10),
                  // Shrinks rather than spilling if the font runs wide.
                  Flexible(
                    child: FittedBox(
                      fit: BoxFit.scaleDown,
                      alignment: Alignment.centerLeft,
                      child: Text.rich(
                        TextSpan(
                          style: AppText.h2,
                          children: [
                            const TextSpan(text: 'Tag'),
                            TextSpan(
                              text: 'Along',
                              style: Flourish.italic(AppText.h2),
                            ),
                          ],
                        ),
                      ),
                    ),
                  ),
                ],
              ),
      ),
      const SizedBox(height: 28),
      if (full)
        AppButton.primary(
          'Post an outing',
          onPressed: () => context.push('/new'),
        )
      else
        Center(
          child: Tooltip(
            message: 'Post an outing',
            child: Stamp(
              key: const ValueKey('rail-post'),
              onTap: () => context.push('/new'),
              semanticLabel: 'Post an outing',
              color: AppColors.primary,
              pressedColor: AppColors.primaryPressed,
              radius: 12,
              width: 44,
              height: 44,
              alignment: Alignment.center,
              child: const AppIcon(AppIcons.plus, color: AppColors.onPrimary),
            ),
          ),
        ),
      const SizedBox(height: 24),
      item(
        icon: AppIcons.home,
        activeIcon: AppIcons.homeActive,
        label: 'Feed',
        active: onFeed,
        goTo: '/',
      ),
      item(
        icon: AppIcons.users22,
        activeIcon: AppIcons.usersActive,
        label: 'Groups',
        active: location.startsWith('/groups'),
        goTo: '/groups',
      ),
      item(
        icon: AppIcons.userPlus,
        activeIcon: AppIcons.userPlusActive,
        label: 'Friends',
        active: location.startsWith('/friends') ||
            location.startsWith('/people'),
        goTo: '/friends',
      ),
      item(
        key: const ValueKey('side-notifications'),
        icon: AppIcons.bell,
        activeIcon: AppIcons.bellActive,
        label: 'Notifications',
        active: location.startsWith('/notifications'),
        showDot: repo.hasNews,
        goTo: '/notifications',
      ),
      item(
        icon: AppIcons.user,
        activeIcon: AppIcons.userActive,
        label: 'Profile',
        active: location.startsWith('/me'),
        goTo: '/me',
      ),
    ];

    return Container(
      width: Wide.navWidth(context),
      decoration: const BoxDecoration(
        color: AppColors.surface,
        border: Border(right: appBorderSide),
      ),
      // Material gives the text its style (without it, Flutter underlines
      // everything in yellow).
      child: Material(
        type: MaterialType.transparency,
        child: SafeArea(
          // Settings sits at the bottom of a tall window. In a short one
          // the whole menu scrolls instead of being cut off.
          child: LayoutBuilder(
            builder: (context, box) => SingleChildScrollView(
              child: ConstrainedBox(
                constraints: BoxConstraints(minHeight: box.maxHeight),
                child: IntrinsicHeight(
                  child: Padding(
                    padding: EdgeInsets.fromLTRB(
                        full ? 18 : 10, 24, full ? 18 : 10, 20),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        ...top,
                        const Spacer(),
                        item(
                          icon: AppIcons.gear,
                          activeIcon: AppIcons.gearActive,
                          label: 'Settings',
                          active: location.startsWith('/settings'),
                          goTo: '/settings',
                        ),
                      ],
                    ),
                  ),
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class _SideItem extends StatefulWidget {
  const _SideItem({
    super.key,
    required this.icon,
    required this.activeIcon,
    required this.label,
    required this.active,
    required this.onTap,
    required this.showLabel,
    this.showDot = false,
  });

  final AppIconData icon;
  final AppIconData activeIcon;
  final String label;
  final bool active;
  final VoidCallback onTap;

  /// False in the narrow strip: just the icon, with the name as a tooltip.
  final bool showLabel;

  /// A gold dot: there is something new.
  final bool showDot;

  @override
  State<_SideItem> createState() => _SideItemState();
}

class _SideItemState extends State<_SideItem> {
  bool _hovered = false;

  @override
  Widget build(BuildContext context) {
    final active = widget.active;
    final ink = active ? AppColors.onSecondary : AppColors.onSurface;
    final icon = AppIcon(active ? widget.activeIcon : widget.icon, color: ink);
    final dot = Container(
      width: 10,
      height: 10,
      decoration: BoxDecoration(
        color: AppColors.primary,
        shape: BoxShape.circle,
        border: active && widget.showLabel ? null : appBorder,
      ),
    );

    final Widget content;
    if (widget.showLabel) {
      content = Row(
        children: [
          icon,
          const SizedBox(width: 12),
          Expanded(
            child: Text(
              AppText.caps(widget.label),
              semanticsLabel: widget.label,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: AppText.chip.copyWith(color: ink),
            ),
          ),
          if (widget.showDot) dot,
        ],
      );
    } else {
      content = Stack(
        clipBehavior: Clip.none,
        alignment: Alignment.center,
        children: [
          icon,
          if (widget.showDot) Positioned(top: -4, right: 8, child: dot),
        ],
      );
    }

    final button = Semantics(
      button: true,
      selected: active,
      label: widget.showLabel ? null : widget.label,
      child: MouseRegion(
        cursor: SystemMouseCursors.click,
        onEnter: (_) => setState(() => _hovered = true),
        onExit: (_) => setState(() => _hovered = false),
        child: GestureDetector(
          behavior: HitTestBehavior.opaque,
          onTap: widget.onTap,
          child: AnimatedContainer(
            duration: const Duration(milliseconds: 80),
            height: 44,
            padding: EdgeInsets.symmetric(
                horizontal: widget.showLabel ? 12 : 0),
            // The current page is the navy pill with the filled icon, the
            // same as the active bottom tab.
            decoration: BoxDecoration(
              color: active
                  ? AppColors.secondary
                  : (_hovered ? AppColors.avatarFill : AppColors.surface),
              borderRadius: BorderRadius.circular(12),
              boxShadow: active ? AppShadows.sm : null,
            ),
            child: content,
          ),
        ),
      ),
    );

    return Padding(
      padding: const EdgeInsets.only(bottom: 6),
      child: widget.showLabel
          ? button
          : Tooltip(message: widget.label, child: button),
    );
  }
}
