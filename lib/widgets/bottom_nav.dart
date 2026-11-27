import 'dart:math';

import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../theme.dart';
import 'app_icon.dart';

/// Figma Bottom Nav. The item for the current page is recolored navy.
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
        border: Border(top: BorderSide(color: AppColors.border)),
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
            label: 'Feed',
            active: onFeed,
            onTap: () => context.go('/'),
          ),
          _NavItem(
            icon: AppIcons.users22,
            label: 'Groups',
            active: location.startsWith('/groups'),
            onTap: () => context.go('/groups'),
          ),
          Material(
            color: AppColors.gold,
            shape: const CircleBorder(),
            clipBehavior: Clip.antiAlias,
            child: InkWell(
              onTap: () => context.push('/new'),
              child: const SizedBox(
                width: 48,
                height: 48,
                child: Center(child: AppIcon(AppIcons.plus)),
              ),
            ),
          ),
          _NavItem(
            icon: AppIcons.userPlus,
            label: 'Friends',
            active: location.startsWith('/friends'),
            onTap: () => context.go('/friends'),
          ),
          _NavItem(
            icon: AppIcons.user,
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
    required this.label,
    required this.active,
    required this.onTap,
  });

  final AppIconData icon;
  final String label;
  final bool active;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final color = active ? AppColors.navy : AppColors.textMuted;
    final iconColor = active ? AppColors.navy : AppColors.iconMuted;
    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(8),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          AppIcon(icon, color: iconColor),
          const SizedBox(height: 4),
          Text(label, style: AppText.nav.copyWith(color: color)),
        ],
      ),
    );
  }
}
