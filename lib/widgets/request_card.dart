import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../models/person.dart';
import '../theme.dart';
import 'avatar.dart';
import 'buttons.dart';

/// Someone waiting for your answer, with Accept and Decline: a friend request
/// on the Friends page, or a request to join an outing you host.
/// Tapping the person opens their profile.
class RequestCard extends StatelessWidget {
  const RequestCard({
    super.key,
    required this.person,
    required this.subtitle,
    required this.onAccept,
    required this.onDecline,
  });

  final Person person;
  final String subtitle;
  final VoidCallback onAccept;
  final VoidCallback onDecline;

  @override
  Widget build(BuildContext context) {
    final p = person;
    return Material(
      color: AppColors.surface,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(14),
        side: const BorderSide(color: AppColors.border),
      ),
      clipBehavior: Clip.antiAlias,
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
        child: Column(
          children: [
            InkWell(
              onTap: () => context.push('/people/${p.id}'),
              child: Row(
                children: [
                  Avatar(p.initials, size: 40),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(p.name, style: AppText.section),
                        const SizedBox(height: 2),
                        Text(subtitle, style: AppText.caption),
                      ],
                    ),
                  ),
                ],
              ),
            ),
            const SizedBox(height: 12),
            Row(
              children: [
                Expanded(
                  child: AppButton.smallPrimary('Accept',
                      expand: true, onPressed: onAccept),
                ),
                const SizedBox(width: 8),
                Expanded(
                  child: AppButton.smallSecondary('Decline',
                      expand: true, onPressed: onDecline),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }
}
