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
///
/// White like every other card. With a mouse over it (laptops), it turns
/// navy with white text, so it is clear which one a click will open.
class OutingCardView extends StatefulWidget {
  const OutingCardView(
    this.outing, {
    super.key,
    this.elevated = false,
    this.highlighted = false,
    this.onHover,
  });

  final Outing outing;

  /// Shown navy as if the mouse were over it (its pin was picked on the map
  /// beside the feed).
  final bool highlighted;

  /// Told when the mouse comes over the card and when it leaves.
  final ValueChanged<bool>? onHover;

  /// Kept for the card that floats over the map. Every card now has the
  /// same hard shadow, so it changes nothing.
  final bool elevated;

  @override
  State<OutingCardView> createState() => _OutingCardViewState();
}

class _OutingCardViewState extends State<OutingCardView> {
  bool _hovered = false;

  bool get _navy => _hovered || widget.highlighted;

  void _setHovered(bool hovered) {
    setState(() => _hovered = hovered);
    widget.onHover?.call(hovered);
  }

  @override
  Widget build(BuildContext context) {
    final repo = RepoScope.of(context);
    final o = widget.outing;
    final cost = costShort(o.estimatedCost);
    // The card's colours, plain or under the mouse.
    final ink = _navy ? AppColors.onSecondary : AppColors.onSurface;
    final muted =
        _navy ? AppColors.onSecondaryMuted : AppColors.onSurfaceVariant;

    final card = _card(context, repo, o, cost, ink, muted);
    return MouseRegion(
      cursor: SystemMouseCursors.click,
      onEnter: (_) => _setHovered(true),
      onExit: (_) => _setHovered(false),
      // An outing that is over is dimmed by a dark scrim. It still opens.
      child: !repo.isOver(o)
          ? card
          : Stack(
              children: [
                card,
                Positioned.fill(
                  child: IgnorePointer(
                    child: DecoratedBox(
                      key: const ValueKey('ended-scrim'),
                      decoration: BoxDecoration(
                        color: AppColors.shadow.withValues(alpha: 0.35),
                        borderRadius: BorderRadius.circular(16),
                      ),
                    ),
                  ),
                ),
              ],
            ),
    );
  }

  Widget _card(BuildContext context, Repo repo, Outing o, String? cost,
      Color ink, Color muted) {
    return Stamp(
      onTap: () => context.push('/outings/${o.id}'),
      color: _navy ? AppColors.secondary : AppColors.surface,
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
                  // The word as well as the scrim, so it doesn't rely on
                  // shade alone.
                  '${repo.isOver(o) ? 'Ended · ' : ''}'
                  '${outingWhen(o, repo.now)}',
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: AppText.meta.copyWith(color: muted),
                ),
              ),
            ],
          ),
          const SizedBox(height: 10),
          Text(o.what, style: AppText.cardTitle.copyWith(color: ink)),
          const SizedBox(height: 10),
          Row(
            children: [
              AppIcon(AppIcons.pin14, color: muted),
              const SizedBox(width: 6),
              Expanded(
                child: Text(
                  '${o.placeName} · ${distanceLabel(repo.milesTo(o))}',
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: AppText.small.copyWith(color: muted),
                ),
              ),
            ],
          ),
          const SizedBox(height: 10),
          DashedDivider(
              color: _navy ? AppColors.secondaryTrack : AppColors.divider),
          const SizedBox(height: 10),
          Row(
            children: [
              AvatarStack([
                for (final id in o.memberIds.take(3)) repo.person(id),
              ]),
              const SizedBox(width: 8),
              Expanded(
                child: Text(
                  goingLabel(repo, o),
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: AppText.meta.copyWith(color: ink),
                ),
              ),
              const SizedBox(width: 6),
              Text(AppText.caps(spotsLabel(o)),
                  style: AppText.tag.copyWith(color: ink)),
              if (cost != null) ...[
                const SizedBox(width: 10),
                Text(
                  AppText.caps(cost),
                  style: AppText.tag.copyWith(color: muted),
                ),
              ],
            ],
          ),
        ],
      ),
    );
  }
}
