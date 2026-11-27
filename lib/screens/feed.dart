import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../data/feed_filters.dart';
import '../data/repo_scope.dart';
import '../models/category.dart';
import '../models/outing.dart';
import '../theme.dart';
import '../util/format.dart';
import '../widgets/app_icon.dart';
import '../widgets/buttons.dart';
import '../widgets/outing_card.dart';
import '../widgets/page.dart';
import '../widgets/pick_chip.dart';
import '../widgets/segmented_tabs.dart';
import '../widgets/sheets.dart';
import '../widgets/stamp.dart';

/// The time chips, shared with the map.
List<Widget> timeChips(FeedFilters filters) => [
      for (final t in TimeFilter.values)
        PickChip(
          label: t.label,
          selected: filters.time == t,
          onTap: () => filters.toggleTime(t),
        ),
    ];

/// The category chips, shared with the map. Each carries its category's
/// colour: a dot when idle, the whole chip when selected.
List<Widget> categoryChips(FeedFilters filters) => [
      for (final c in Category.values)
        PickChip(
          label: c.label,
          category: c,
          selected: filters.categories.contains(c),
          onTap: () => filters.toggleCategory(c),
        ),
    ];

/// 02 Feed  ·  /
class FeedScreen extends StatelessWidget {
  const FeedScreen({super.key});

  @override
  Widget build(BuildContext context) {
    final repo = RepoScope.of(context);
    final filters = FiltersScope.of(context);
    final outings = repo.feed(
      tab: filters.tab,
      time: filters.time,
      categories: filters.categories,
      friendsGoing: filters.friendsGoing,
      sort: filters.sort,
    );
    final explore = filters.tab == FeedTab.explore;
    final heading = '${filters.time?.label ?? 'Coming up'} '
        '${explore ? 'near you' : 'from friends & groups'}';

    return AppPage(
      children: [
        Row(
          children: [
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    AppText.caps('Hi, ${repo.me.firstName}'),
                    semanticsLabel: 'Hi, ${repo.me.firstName}',
                    style: AppText.label,
                  ),
                  const SizedBox(height: 2),
                  Flourish('What\'s happening', style: AppText.h1, maxLines: 1),
                ],
              ),
            ),
            IconStampButton(
              key: const ValueKey('notifications-bell'),
              icon: AppIcons.bell,
              label: 'Notifications',
              showDot: repo.hasNews,
              onPressed: () => context.push('/notifications'),
            ),
            const SizedBox(width: 10),
            IconStampButton(
              icon: AppIcons.map,
              label: 'Map',
              onPressed: () => context.go('/map'),
            ),
          ],
        ),
        SegmentedTabs(
          labels: const ['Explore', 'Friends & Groups'],
          selected: explore ? 0 : 1,
          onChanged: (i) => filters.setTab(
              i == 0 ? FeedTab.explore : FeedTab.friendsAndGroups),
        ),
        FullBleed(child: ChipScroller(children: timeChips(filters))),
        FullBleed(
          child: ChipScroller(
            children: [
              ...categoryChips(filters),
              PickChip(
                label: 'Friends going',
                selected: filters.friendsGoing,
                onTap: filters.toggleFriendsGoing,
              ),
            ],
          ),
        ),
        // The one loud card on the screen: whatever is first in the list.
        if (outings.isNotEmpty) _NextUpCard(outings.first),
        Row(
          children: [
            Expanded(child: Text(heading, style: AppText.section)),
            TextAction(
              filters.sort == FeedSort.soonest ? 'Soonest first' : 'Nearest first',
              style: AppText.meta.copyWith(color: AppColors.accent),
              onPressed: () async {
                filters.toggleSort();
                if (filters.sort != FeedSort.nearest) return;
                // Nearest to where? Ask for the real position the first
                // time; after that this just refreshes it.
                final ok = await repo.useMyLocation(ask: true);
                if (!ok && context.mounted) {
                  toast(context,
                      'Location is off, so distances are from Sproul Plaza.');
                }
              },
            ),
          ],
        ),
        if (outings.isEmpty)
          EmptyNote(
            explore
                ? 'Nothing matches those filters yet. Clear a chip, or post '
                    'the outing you\'re looking for.'
                : 'No outings from your friends or groups match yet.',
          ),
        for (final o in outings.skip(1)) OutingCardView(o),
      ],
    );
  }
}

/// The navy highlight card at the top of the feed: the first outing in the
/// list, with how full it is and a button to join straight from here.
class _NextUpCard extends StatelessWidget {
  const _NextUpCard(this.outing);

  final Outing outing;

  @override
  Widget build(BuildContext context) {
    final repo = RepoScope.of(context);
    final o = outing;
    final soon = o.startsAt.difference(repo.now) < const Duration(hours: 3);
    final mine = o.hostId == repo.meId;
    final going = o.memberIds.contains(repo.meId);
    final asked = o.requestedIds.contains(repo.meId);
    void open() => context.push('/outings/${o.id}');

    // What the gold button says, and whether it acts or just opens the page.
    final (label, canJoin) = switch (null) {
      _ when mine => ('View', false),
      _ when going => ('Going', false),
      _ when asked => ('Asked', false),
      _ when o.isFull => ('Full', false),
      _ when o.requiresApproval => ('Ask', true),
      _ => ('Join', true),
    };

    return HighlightCard(
      onTap: open,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            AppText.caps(
                '${soon ? 'Starting soon' : 'Next up'} · ${o.category.label}'),
            style: AppText.label.copyWith(color: AppColors.onSecondaryMuted),
          ),
          const SizedBox(height: 4),
          Flourish(
            o.what,
            maxLines: 2,
            style: AppText.h1.copyWith(
              color: AppColors.onSecondary,
              letterSpacing: 0,
              height: 1.2,
            ),
          ),
          const SizedBox(height: 4),
          Text(
            '${whenLabel(o.startsAt, repo.now)} · ${o.placeName} · '
            '${o.goingCount} of ${o.expectedSize} going',
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: AppText.meta.copyWith(color: AppColors.onSecondaryMuted),
          ),
          const SizedBox(height: 10),
          ProgressBar(o.goingCount / o.expectedSize),
          const SizedBox(height: 10),
          Row(
            children: [
              Expanded(
                child: Text(
                  AppText.caps(spotsLabel(o)),
                  style: AppText.tag.copyWith(color: AppColors.onSecondary),
                ),
              ),
              AppButton.smallPrimary(
                label,
                onPressed: !canJoin
                    ? open
                    : () async {
                        final asks = o.requiresApproval;
                        final ok =
                            await tryRule(context, () => repo.joinOuting(o.id));
                        if (ok && context.mounted) {
                          toast(
                              context,
                              asks
                                  ? 'Request sent. '
                                      '${repo.person(o.hostId).firstName} will answer.'
                                  : 'You\'re going.');
                        }
                      },
              ),
            ],
          ),
        ],
      ),
    );
  }
}
