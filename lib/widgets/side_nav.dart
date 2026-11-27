import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../data/repo_scope.dart';
import '../theme.dart';
import 'app_icon.dart';
import 'bottom_nav.dart';
import 'buttons.dart';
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

/// The website's menu on laptops: the same places as the bottom tabs, plus
/// notifications and settings, with the gold Post button at the top.
class SideNav extends StatelessWidget {
  const SideNav({super.key, required this.location});

  final String location;

  static const width = 248.0;

  @override
  Widget build(BuildContext context) {
    final repo = RepoScope.of(context);
    final onFeed = location == '/' ||
        location.startsWith('/map') ||
        location.startsWith('/outings') ||
        location == '/new';

    return Container(
      width: width,
      decoration: const BoxDecoration(
        color: AppColors.surface,
        border: Border(right: appBorderSide),
      ),
      // Material gives the text its style (without it, Flutter underlines
      // everything in yellow).
      child: Material(
        type: MaterialType.transparency,
        child: SafeArea(
          child: Padding(
            padding: const EdgeInsets.fromLTRB(18, 24, 18, 20),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                GestureDetector(
                  behavior: HitTestBehavior.opaque,
                  onTap: () => context.go('/'),
                  child: Row(
                    children: [
                      Container(
                        width: 40,
                        height: 40,
                        alignment: Alignment.center,
                        decoration: BoxDecoration(
                          color: AppColors.secondary,
                          borderRadius: BorderRadius.circular(12),
                        ),
                        child: Text(
                          'TA',
                          style: AppText.h2.copyWith(
                            fontSize: 17,
                            color: AppColors.primary,
                          ),
                        ),
                      ),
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
                AppButton.primary(
                  'Post an outing',
                  onPressed: () => context.push('/new'),
                ),
                const SizedBox(height: 24),
                _SideItem(
                  icon: AppIcons.home,
                  activeIcon: AppIcons.homeActive,
                  label: 'Feed',
                  active: onFeed,
                  onTap: () => context.go('/'),
                ),
                _SideItem(
                  icon: AppIcons.users22,
                  activeIcon: AppIcons.usersActive,
                  label: 'Groups',
                  active: location.startsWith('/groups'),
                  onTap: () => context.go('/groups'),
                ),
                _SideItem(
                  icon: AppIcons.userPlus,
                  activeIcon: AppIcons.userPlusActive,
                  label: 'Friends',
                  active: location.startsWith('/friends') ||
                      location.startsWith('/people'),
                  onTap: () => context.go('/friends'),
                ),
                _SideItem(
                  key: const ValueKey('side-notifications'),
                  icon: AppIcons.bell,
                  activeIcon: AppIcons.bellActive,
                  label: 'Notifications',
                  active: location.startsWith('/notifications'),
                  showDot: repo.hasNews,
                  onTap: () => context.go('/notifications'),
                ),
                _SideItem(
                  icon: AppIcons.user,
                  activeIcon: AppIcons.userActive,
                  label: 'Profile',
                  active: location.startsWith('/me'),
                  onTap: () => context.go('/me'),
                ),
                const Spacer(),
                _SideItem(
                  icon: AppIcons.gear,
                  activeIcon: AppIcons.gearActive,
                  label: 'Settings',
                  active: location.startsWith('/settings'),
                  onTap: () => context.go('/settings'),
                ),
              ],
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
    this.showDot = false,
  });

  final AppIconData icon;
  final AppIconData activeIcon;
  final String label;
  final bool active;
  final VoidCallback onTap;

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
    return Padding(
      padding: const EdgeInsets.only(bottom: 6),
      child: Semantics(
        button: true,
        selected: active,
        child: MouseRegion(
          cursor: SystemMouseCursors.click,
          onEnter: (_) => setState(() => _hovered = true),
          onExit: (_) => setState(() => _hovered = false),
          child: GestureDetector(
            behavior: HitTestBehavior.opaque,
            onTap: widget.onTap,
            child: AnimatedContainer(
              duration: const Duration(milliseconds: 80),
              padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
              // The current page is the navy pill with the filled icon, the
              // same as the active bottom tab.
              decoration: BoxDecoration(
                color: active
                    ? AppColors.secondary
                    : (_hovered ? AppColors.avatarFill : AppColors.surface),
                borderRadius: BorderRadius.circular(12),
                boxShadow: active ? AppShadows.sm : null,
              ),
              child: Row(
                children: [
                  AppIcon(active ? widget.activeIcon : widget.icon, color: ink),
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
                  if (widget.showDot)
                    Container(
                      width: 10,
                      height: 10,
                      decoration: BoxDecoration(
                        color: AppColors.primary,
                        shape: BoxShape.circle,
                        border: active ? null : appBorder,
                      ),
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
