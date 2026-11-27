import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../data/feed_filters.dart';
import '../data/repo_scope.dart';
import '../models/category.dart';
import '../theme.dart';
import '../widgets/app_icon.dart';
import '../widgets/buttons.dart';
import '../widgets/outing_card.dart';
import '../widgets/page.dart';
import '../widgets/pick_chip.dart';
import '../widgets/segmented_tabs.dart';
import '../widgets/sheets.dart';

/// The time chips, shared with the map.
List<Widget> timeChips(FeedFilters filters) => [
      for (final t in TimeFilter.values)
        PickChip(
          label: t.label,
          selected: filters.time == t,
          onTap: () => filters.toggleTime(t),
        ),
    ];

/// The category chips, shared with the map.
List<Widget> categoryChips(FeedFilters filters) => [
      for (final c in Category.values)
        PickChip(
          label: c.label,
          selected: filters.categories.contains(c),
          onTap: () => filters.toggleCategory(c),
        ),
    ];

/// The square buttons at the top right of the feed (notifications, map).
class _HeaderButton extends StatelessWidget {
  const _HeaderButton({
    super.key,
    required this.icon,
    required this.onTap,
    this.showDot = false,
  });

  final AppIconData icon;
  final VoidCallback onTap;

  /// A gold dot in the corner: something unread.
  final bool showDot;

  @override
  Widget build(BuildContext context) {
    return Stack(
      clipBehavior: Clip.none,
      children: [
        Material(
          color: AppColors.surface,
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(12),
            side: const BorderSide(color: AppColors.border),
          ),
          clipBehavior: Clip.antiAlias,
          child: InkWell(
            onTap: onTap,
            child: SizedBox(
              width: 44,
              height: 44,
              child: Center(child: AppIcon(icon)),
            ),
          ),
        ),
        if (showDot)
          Positioned(
            top: -3,
            right: -3,
            child: Container(
              width: 14,
              height: 14,
              decoration: BoxDecoration(
                color: AppColors.gold,
                shape: BoxShape.circle,
                border: Border.all(color: AppColors.page, width: 2),
              ),
            ),
          ),
      ],
    );
  }
}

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
                  Text('Hi, ${repo.me.firstName}', style: AppText.small),
                  const SizedBox(height: 2),
                  Text('What\'s happening', style: AppText.h1),
                ],
              ),
            ),
            _HeaderButton(
              key: const ValueKey('notifications-bell'),
              icon: AppIcons.bell,
              showDot: repo.hasNews,
              onTap: () => context.push('/notifications'),
            ),
            const SizedBox(width: 8),
            _HeaderButton(
              icon: AppIcons.map,
              onTap: () => context.go('/map'),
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
        Row(
          children: [
            Expanded(child: Text(heading, style: AppText.section)),
            TextAction(
              filters.sort == FeedSort.soonest ? 'Soonest first' : 'Nearest first',
              style: AppText.meta.copyWith(color: AppColors.blue),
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
        for (final o in outings) OutingCardView(o),
      ],
    );
  }
}
