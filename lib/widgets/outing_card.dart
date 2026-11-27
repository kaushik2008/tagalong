import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../data/repo_scope.dart';
import '../models/outing.dart';
import '../theme.dart';
import '../util/format.dart';
import 'app_icon.dart';
import 'avatar.dart';
import 'pick_chip.dart';

/// Figma Outing Card. Tapping it opens the outing.
class OutingCardView extends StatelessWidget {
  const OutingCardView(this.outing, {super.key, this.elevated = false});

  final Outing outing;

  /// Adds the drop shadow used when the card floats over the map.
  final bool elevated;

  @override
  Widget build(BuildContext context) {
    final repo = RepoScope.of(context);
    final o = outing;
    final host = repo.person(o.hostId);
    final others = o.goingCount - 1;
    final going =
        others == 0 ? '${host.firstName} going' : '${host.firstName} + $others going';
    final spots = o.hardLimit
        ? (o.isFull ? 'Full' : '${plural(o.spotsLeft, 'spot')} left')
        : (o.isRepeating ? repeatShort(o.repeatDays) : 'No limit');
    final cost = costShort(o.estimatedCost);

    return Material(
      color: AppColors.surface,
      elevation: elevated ? 6 : 0,
      shadowColor: const Color(0x66000000),
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(16),
        side: const BorderSide(color: AppColors.border),
      ),
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        onTap: () => context.push('/outings/${o.id}'),
        child: Padding(
          padding: const EdgeInsets.all(16),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  CategoryTag(o.category.label),
                  Text(whenLabel(o.startsAt, repo.now), style: AppText.meta),
                ],
              ),
              const SizedBox(height: 10),
              Text(o.what, style: AppText.cardTitle),
              const SizedBox(height: 10),
              Row(
                children: [
                  const AppIcon(AppIcons.pin14),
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
              const Divider(height: 1, thickness: 1, color: AppColors.border),
              const SizedBox(height: 10),
              Row(
                children: [
                  AvatarStack([
                    for (final id in o.memberIds.take(3))
                      repo.person(id).initials,
                  ]),
                  const SizedBox(width: 8),
                  Expanded(
                    child: Text(
                      going,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: AppText.meta.copyWith(color: AppColors.textPrimary),
                    ),
                  ),
                  const SizedBox(width: 4),
                  Text(
                    spots,
                    style: AppText.meta.copyWith(
                      color: AppColors.blue,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                  if (cost != null) ...[
                    const SizedBox(width: 10),
                    Text(cost, style: AppText.meta),
                  ],
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }
}
