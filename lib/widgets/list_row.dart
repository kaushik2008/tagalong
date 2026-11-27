import 'package:material_ui/material_ui.dart';

import '../models/person.dart';
import '../theme.dart';
import 'avatar.dart';
import 'stamp.dart';

/// Figma List Row: avatar, title, subtitle and a trailing word.
/// Used for groups, people and attendees.
class ListRow extends StatelessWidget {
  const ListRow({
    super.key,
    this.initials,
    this.person,
    required this.title,
    required this.subtitle,
    this.trailing,
    this.onTap,
    this.onTrailingTap,
  }) : assert(initials != null || person != null);

  /// Letters for the tile on the left (a group's short name).
  final String? initials;

  /// For a row about a student: their photo, or their initials.
  final Person? person;
  final String title;
  final String subtitle;

  /// Shown as an uppercase label ("VIEW", "REQUESTED").
  final String? trailing;
  final VoidCallback? onTap;

  /// Makes just the trailing word tappable (e.g. "Remove").
  final VoidCallback? onTrailingTap;

  @override
  Widget build(BuildContext context) {
    Widget? trailingText = trailing == null
        ? null
        : Text(
            AppText.caps(trailing!),
            semanticsLabel: trailing,
            style: AppText.tag,
          );
    if (trailingText != null && onTrailingTap != null) {
      trailingText = GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTap: onTrailingTap,
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 4, vertical: 12),
          child: trailingText,
        ),
      );
    }
    return Stamp(
      onTap: onTap,
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
      child: Row(
        children: [
          if (person != null)
            PersonAvatar(person!, size: 40)
          else
            Avatar(initials!, size: 40),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  title,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: AppText.rowTitle,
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
    );
  }
}
