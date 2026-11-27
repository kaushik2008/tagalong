import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../data/repo.dart';
import '../data/repo_scope.dart';
import '../models/outing.dart';
import '../theme.dart';
import '../util/format.dart';
import 'app_icon.dart';
import 'avatar.dart';
import 'pick_chip.dart';
import 'stamp.dart';

/// "Maya + 1 going" (the host first).
String goingLabel(Repo repo, Outing o) {
  final host = repo.person(o.hostId);
  final others = o.goingCount - 1;
  return others == 0
      ? '${host.firstName} going'
      : '${host.firstName} + $others going';
}

/// "2 spots left", "Full", "M/W/F" for a series, or "No limit".
String spotsLabel(Outing o) => o.hardLimit
    ? (o.isFull ? 'Full' : '${plural(o.spotsLeft, 'spot')} left')
    : (o.isRepeating ? repeatShort(o.repeatDays) : 'No limit');

/// Figma Outing Card. Tapping it opens the outing.
class OutingCardView extends StatelessWidget {
  const OutingCardView(this.outing, {super.key, this.elevated = false});

  final Outing outing;

  /// Kept for the card that floats over the map. Every card now has the
  /// same hard shadow, so it changes nothing.
  final bool elevated;

  @override
  Widget build(BuildContext context) {
    final repo = RepoScope.of(context);
    final o = outing;
    final cost = costShort(o.estimatedCost);

    return Stamp(
      onTap: () => context.push('/outings/${o.id}'),
      padding: const EdgeInsets.all(16),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              CategoryTag(o.category),
              const SizedBox(width: 8),
              Flexible(
                child: Text(
                  whenLabel(o.startsAt, repo.now),
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: AppText.meta,
                ),
              ),
            ],
          ),
          const SizedBox(height: 10),
          Text(o.what, style: AppText.cardTitle),
          const SizedBox(height: 10),
          Row(
            children: [
              const AppIcon(AppIcons.pin14, color: AppColors.onSurfaceVariant),
              const SizedBox(width: 6),
              Expanded(
                child: Text(
                  '${o.placeName} · ${distanceLabel(repo.milesTo(o))}',
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: AppText.small,
                ),
              ),
            ],
          ),
          const SizedBox(height: 10),
          const DashedDivider(),
          const SizedBox(height: 10),
          Row(
            children: [
              AvatarStack([
                for (final id in o.memberIds.take(3)) repo.person(id).initials,
              ]),
              const SizedBox(width: 8),
              Expanded(
                child: Text(
                  goingLabel(repo, o),
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: AppText.meta.copyWith(color: AppColors.onSurface),
                ),
              ),
              const SizedBox(width: 6),
              Text(AppText.caps(spotsLabel(o)), style: AppText.tag),
              if (cost != null) ...[
                const SizedBox(width: 10),
                Text(
                  AppText.caps(cost),
                  style: AppText.tag
                      .copyWith(color: AppColors.onSurfaceVariant),
                ),
              ],
            ],
          ),
        ],
      ),
    );
  }
}
