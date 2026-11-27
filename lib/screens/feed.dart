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
            Material(
              color: AppColors.surface,
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(12),
                side: const BorderSide(color: AppColors.border),
              ),
              clipBehavior: Clip.antiAlias,
              child: InkWell(
                onTap: () => context.go('/map'),
                child: const SizedBox(
                  width: 44,
                  height: 44,
                  child: Center(child: AppIcon(AppIcons.map)),
                ),
              ),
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
              onPressed: filters.toggleSort,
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
