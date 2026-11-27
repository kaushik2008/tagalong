import 'dart:math';

import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../theme.dart';
import 'app_icon.dart';
import 'stamp.dart';

/// Figma Bottom Nav. The current page's item is a navy square holding a
/// white filled icon; the rest are muted outlines. Post is the gold square
/// in the middle.
class BottomNav extends StatelessWidget {
  const BottomNav({super.key, required this.location});

  /// The current route path, e.g. "/groups/unit2".
  final String location;

  @override
  Widget build(BuildContext context) {
    final onFeed = location == '/' || location.startsWith('/map');
    return Container(
      decoration: const BoxDecoration(
        color: AppColors.surface,
        border: Border(top: appBorderSide),
        // The one soft shadow in the app: a faint glow above the bar.
        boxShadow: [
          BoxShadow(
            color: Color(0x0D000000),
            offset: Offset(0, -2),
            blurRadius: 10,
          ),
        ],
      ),
      padding: EdgeInsets.fromLTRB(
        24,
        10,
        24,
        max(26, MediaQuery.paddingOf(context).bottom + 10),
      ),
      child: Row(
        mainAxisAlignment: MainAxisAlignment.spaceBetween,
        children: [
          _NavItem(
            icon: AppIcons.home,
            activeIcon: AppIcons.homeActive,
            label: 'Feed',
            active: onFeed,
            onTap: () => context.go('/'),
          ),
          _NavItem(
            icon: AppIcons.users22,
            activeIcon: AppIcons.usersActive,
            label: 'Groups',
            active: location.startsWith('/groups'),
            onTap: () => context.go('/groups'),
          ),
          Padding(
            // Sits a little higher than its neighbours.
            padding: const EdgeInsets.only(bottom: 10),
            child: Stamp(
              onTap: () => context.push('/new'),
              semanticLabel: 'Post an outing',
              color: AppColors.primary,
              pressedColor: AppColors.primaryPressed,
              width: 48,
              height: 48,
              alignment: Alignment.center,
              child: const AppIcon(AppIcons.plus, color: AppColors.onPrimary),
            ),
          ),
          _NavItem(
            icon: AppIcons.userPlus,
            activeIcon: AppIcons.userPlusActive,
            label: 'Friends',
            active: location.startsWith('/friends'),
            onTap: () => context.go('/friends'),
          ),
          _NavItem(
            icon: AppIcons.user,
            activeIcon: AppIcons.userActive,
            label: 'Profile',
            active: location.startsWith('/me'),
            onTap: () => context.go('/me'),
          ),
        ],
      ),
    );
  }
}

class _NavItem extends StatelessWidget {
  const _NavItem({
    required this.icon,
    required this.activeIcon,
    required this.label,
    required this.active,
    required this.onTap,
  });

  final AppIconData icon;
  final AppIconData activeIcon;
  final String label;
  final bool active;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return GestureDetector(
      behavior: HitTestBehavior.opaque,
      onTap: onTap,
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Container(
            width: 44,
            height: 44,
            alignment: Alignment.center,
            decoration: active
                ? BoxDecoration(
                    color: AppColors.secondary,
                    borderRadius: BorderRadius.circular(12),
                    boxShadow: AppShadows.sm,
                  )
                : null,
            // Active is shown by the pill and the filled icon, not colour
            // alone.
            child: active
                ? AppIcon(activeIcon, color: AppColors.onSecondary)
                : AppIcon(icon, color: AppColors.onSurfaceVariant),
          ),
          const SizedBox(height: 2),
          Text(
            AppText.caps(label),
            semanticsLabel: label,
            style: AppText.nav.copyWith(
              color: active ? AppColors.onSurface : AppColors.onSurfaceVariant,
            ),
          ),
        ],
      ),
    );
  }
}
