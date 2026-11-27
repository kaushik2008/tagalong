import 'package:material_ui/material_ui.dart';

import '../theme.dart';
import 'avatar.dart';

/// Figma List Row: avatar, title, subtitle and a trailing word.
/// Used for groups, people and attendees.
class ListRow extends StatelessWidget {
  const ListRow({
    super.key,
    required this.initials,
    required this.title,
    required this.subtitle,
    this.trailing,
    this.onTap,
    this.onTrailingTap,
  });

  final String initials;
  final String title;
  final String subtitle;
  final String? trailing;
  final VoidCallback? onTap;

  /// Makes just the trailing word tappable (e.g. "Remove").
  final VoidCallback? onTrailingTap;

  @override
  Widget build(BuildContext context) {
    Widget? trailingText = trailing == null
        ? null
        : Text(
            trailing!,
            style: AppText.smallStrong.copyWith(color: AppColors.navy),
          );
    if (trailingText != null && onTrailingTap != null) {
      trailingText = InkWell(
        onTap: onTrailingTap,
        borderRadius: BorderRadius.circular(6),
        child: Padding(padding: const EdgeInsets.all(4), child: trailingText),
      );
    }
    return Material(
      color: AppColors.surface,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(14),
        side: const BorderSide(color: AppColors.border),
      ),
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        onTap: onTap,
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
          child: Row(
            children: [
              Avatar(initials, size: 40),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      title,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: AppText.section,
                    ),
                    const SizedBox(height: 2),
                    Text(
                      subtitle,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: AppText.caption,
                    ),
                  ],
                ),
              ),
              if (trailingText != null) ...[
                const SizedBox(width: 12),
                trailingText,
              ],
            ],
          ),
        ),
      ),
    );
  }
}
