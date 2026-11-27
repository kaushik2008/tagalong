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
    this.tallButtons = false,
  });

  final Person person;
  final String subtitle;
  final VoidCallback onAccept;
  final VoidCallback onDecline;

  /// Accept and Decline at a full 44 px tall (see [AppButton.tall]).
  final bool tallButtons;

  @override
  Widget build(BuildContext context) {
    final p = person;
    return Container(
      decoration: stampDecoration(radius: 14),
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
      child: Column(
        children: [
          GestureDetector(
            behavior: HitTestBehavior.opaque,
            onTap: () => context.push('/people/${p.id}'),
            child: Row(
              children: [
                PersonAvatar(p, size: 40),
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
                    expand: true, tall: tallButtons, onPressed: onAccept),
              ),
              const SizedBox(width: 8),
              Expanded(
                child: AppButton.smallSecondary('Decline',
                    expand: true, tall: tallButtons, onPressed: onDecline),
              ),
            ],
          ),
        ],
      ),
    );
  }
}
