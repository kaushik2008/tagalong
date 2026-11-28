import 'package:flutter_map/flutter_map.dart';
import 'package:go_router/go_router.dart';
import 'package:latlong2/latlong.dart';
import 'package:material_ui/material_ui.dart';

import '../data/feed_filters.dart';
import '../data/repo.dart';
import '../data/repo_scope.dart';
import '../models/category.dart';
import '../models/outing.dart';
import '../services/location.dart';
import '../theme.dart';
import '../util/format.dart';
import '../widgets/app_icon.dart';
import '../widgets/buttons.dart';
import '../widgets/outing_card.dart';
import '../widgets/outing_map.dart';
import '../widgets/page.dart';
import '../widgets/pick_chip.dart';
import '../widgets/segmented_tabs.dart';
import '../widgets/sheets.dart';
import '../widgets/wide.dart';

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

/// What the feed shows for the chips as they are set now.
class _Feed {
  _Feed(Repo repo, FeedFilters filters)
      : explore = filters.tab == FeedTab.explore,
        past = filters.time == TimeFilter.past {
    final outings = repo.feed(
      tab: filters.tab,
      time: filters.time,
      categories: filters.categories,
      friendsGoing: filters.friendsGoingApplies,
      sort: filters.sort,
    );
    if (past) {
      // "Past": one group per day. The outings arrive latest first, so the
      // days come out most recent first too.
      final byDay = <DateTime, List<Outing>>{};
      for (final o in outings) {
        byDay.putIfAbsent(dateOnly(o.startsAt), () => []).add(o);
      }
      days = [
        for (final MapEntry(key: day, value: onThatDay) in byDay.entries)
          (label: pastDayLabel(day, repo.now), outings: onThatDay),
      ];
      upcoming = const [];
      started = const [];
    } else {
      // Still to come first. What has already started sits at the end,
      // under its own small label.
      upcoming = [
        for (final o in outings)
          if (!repo.hasStarted(o)) o,
      ];
      started = [
        for (final o in outings)
          if (repo.hasStarted(o)) o,
      ];
      days = const [];
    }
    heading = '${filters.time?.label ?? 'Coming up'} '
        '${explore ? 'near you' : 'from friends & groups'}';
  }

  final bool explore;

  /// The "Past" chip is on: outings that are over, grouped by day.
  final bool past;
  late final List<Outing> upcoming;
  late final List<Outing> started;

  /// Only with [past]: each day's outings, the most recent day first.
  late final List<({String label, List<Outing> outings})> days;
  late final String heading;

  bool get isEmpty => upcoming.isEmpty && started.isEmpty && days.isEmpty;

  String get emptyNote => past
      ? 'Nothing here yet. Outings show up under Past once they are over.'
      : explore
          ? 'Nothing matches those filters yet. Clear a chip, or post the '
              'outing you\'re looking for.'
          : 'No outings from your friends or groups match yet.';
}

/// "Hi, Maya" over the page's title.
class _Greeting extends StatelessWidget {
  const _Greeting();

  @override
  Widget build(BuildContext context) {
    final me = RepoScope.of(context).me;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          AppText.caps('Hi, ${me.firstName}'),
          semanticsLabel: 'Hi, ${me.firstName}',
          style: AppText.label,
        ),
        const SizedBox(height: 2),
        Flourish('What\'s happening', style: AppText.h1, maxLines: 1),
      ],
    );
  }
}

/// Explore / Friends & Groups.
class _Tabs extends StatelessWidget {
  const _Tabs();

  @override
  Widget build(BuildContext context) {
    final filters = FiltersScope.of(context);
    return SegmentedTabs(
      labels: const ['Explore', 'Friends & Groups'],
      selected: filters.tab == FeedTab.explore ? 0 : 1,
      onChanged: (i) => filters
          .setTab(i == 0 ? FeedTab.explore : FeedTab.friendsAndGroups),
    );
  }
}

/// "Soonest first" / "Nearest first".
class _SortToggle extends StatelessWidget {
  const _SortToggle();

  @override
  Widget build(BuildContext context) {
    final repo = RepoScope.of(context);
    final filters = FiltersScope.of(context);
    return TextAction(
      filters.sort == FeedSort.soonest ? 'Soonest first' : 'Nearest first',
      style: AppText.meta.copyWith(color: AppColors.accent),
      onPressed: () async {
        filters.toggleSort();
        if (filters.sort != FeedSort.nearest) return;
        // Nearest to where? Ask for the real position the first time; after
        // that this just refreshes it.
        final ok = await repo.useMyLocation(ask: true);
        if (!ok && context.mounted) {
          toast(context,
              'Location is off, so distances are from Sproul Plaza.');
        }
      },
    );
  }
}

/// The small label above a group of outings: "Already started", or a day
/// under the "Past" chip ("Yesterday", "Wed, Nov 25").
class _GroupLabel extends StatelessWidget {
  const _GroupLabel(this.text);

  final String text;

  @override
  Widget build(BuildContext context) => Text(
        AppText.caps(text),
        semanticsLabel: text,
        style: AppText.label,
      );
}

/// 02 Feed  ·  /
class FeedScreen extends StatelessWidget {
  const FeedScreen({super.key});

  @override
  Widget build(BuildContext context) {
    // The wide website: a grid of cards, with the map beside it when the
    // window has room.
    if (Wide.of(context)) return const _WideFeed();

    final repo = RepoScope.of(context);
    final filters = FiltersScope.of(context);
    final feed = _Feed(repo, filters);

    return AppPage(
      children: [
        Row(
          children: [
            const Expanded(child: _Greeting()),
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
        const _Tabs(),
        FullBleed(child: ChipScroller(children: timeChips(filters))),
        FullBleed(
          child: ChipScroller(
            children: [
              ...categoryChips(filters),
              // Explore only: on Friends & Groups it would say nothing new.
              if (feed.explore)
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
            Expanded(child: Text(feed.heading, style: AppText.section)),
            // Past outings are always in date order.
            if (!feed.past) const _SortToggle(),
          ],
        ),
        if (feed.isEmpty) EmptyNote(feed.emptyNote),
        // Every outing is the same white card, under the heading.
        for (final o in feed.upcoming) OutingCardView(o),
        if (feed.started.isNotEmpty) ...[
          const _GroupLabel('Already started'),
          for (final o in feed.started) OutingCardView(o),
        ],
        // "Past": a heading for each day, the most recent first.
        for (final day in feed.days) ...[
          _GroupLabel(day.label),
          for (final o in day.outings) OutingCardView(o),
        ],
      ],
    );
  }
}

/// The feed on the wide website: a grid of cards and, when the window has
/// room ([Wide.mapBeside]), the same outings as pins on a map on the right.
/// Without the room, the Map button opens the map as on a phone.
///
/// List and map are linked. A card under the mouse lights up its pin, and a
/// pin that is clicked lights up its card and scrolls it into view.
class _WideFeed extends StatefulWidget {
  const _WideFeed();

  @override
  State<_WideFeed> createState() => _WideFeedState();
}

class _WideFeedState extends State<_WideFeed> {
  /// The card the mouse is over.
  String? _hoverId;

  /// The outing whose pin was clicked last.
  String? _pickedId;

  final _cardKeys = <String, GlobalKey>{};

  void _pick(String id) {
    setState(() => _pickedId = id);
    final card = _cardKeys[id]?.currentContext;
    if (card != null) {
      Scrollable.ensureVisible(
        card,
        duration: const Duration(milliseconds: 250),
        alignment: 0.2,
      );
    }
  }

  Widget _card(Outing o) => KeyedSubtree(
        key: _cardKeys.putIfAbsent(o.id, GlobalKey.new),
        child: OutingCardView(
          o,
          highlighted: o.id == _pickedId,
          onHover: (over) => setState(() {
            if (over) {
              _hoverId = o.id;
            } else if (_hoverId == o.id) {
              _hoverId = null;
            }
          }),
        ),
      );

  @override
  Widget build(BuildContext context) {
    final repo = RepoScope.of(context);
    final filters = FiltersScope.of(context);
    final feed = _Feed(repo, filters);
    final beside = Wide.mapBeside(context);
    final gutter = Wide.gutter(context);
    final mapWidth = (Wide.room(context) * 0.36).clamp(320.0, 760.0);

    return Scaffold(
      backgroundColor: AppColors.background,
      body: Row(
        children: [
          Expanded(
            child: SingleChildScrollView(
              // A little tighter than other pages, to give the cards room.
              padding: EdgeInsets.fromLTRB(gutter - 4, 28, gutter - 12, 48),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Row(
                    children: [
                      const Expanded(child: _Greeting()),
                      // The bell, as on a phone (not an item in the menu).
                      IconStampButton(
                        key: const ValueKey('notifications-bell'),
                        icon: AppIcons.bell,
                        label: 'Notifications',
                        showDot: repo.hasNews,
                        onPressed: () => context.push('/notifications'),
                      ),
                      // With no map on the page, the way to it.
                      if (!beside) ...[
                        const SizedBox(width: 10),
                        IconStampButton(
                          icon: AppIcons.map,
                          label: 'Map',
                          onPressed: () => context.go('/map'),
                        ),
                      ],
                    ],
                  ),
                  const SizedBox(height: 20),
                  Row(
                    children: [
                      Flexible(
                        child: ConstrainedBox(
                          constraints: const BoxConstraints(maxWidth: 380),
                          child: const _Tabs(),
                        ),
                      ),
                      const SizedBox(width: 16),
                      if (!feed.past) const _SortToggle(),
                    ],
                  ),
                  const SizedBox(height: 18),
                  ChipScroller(inset: 0, children: timeChips(filters)),
                  const SizedBox(height: 10),
                  ChipScroller(
                    inset: 0,
                    children: [
                      ...categoryChips(filters),
                      if (feed.explore)
                        PickChip(
                          label: 'Friends going',
                          selected: filters.friendsGoing,
                          onTap: filters.toggleFriendsGoing,
                        ),
                    ],
                  ),
                  const SizedBox(height: 24),
                  Text(feed.heading, style: AppText.section),
                  const SizedBox(height: 14),
                  if (feed.isEmpty) EmptyNote(feed.emptyNote),
                  Tiles(
                    [for (final o in feed.upcoming) _card(o)],
                    minWidth: 290,
                  ),
                  if (feed.started.isNotEmpty) ...[
                    const SizedBox(height: 24),
                    const _GroupLabel('Already started'),
                    const SizedBox(height: 12),
                    Tiles(
                      [for (final o in feed.started) _card(o)],
                      minWidth: 290,
                    ),
                  ],
                  for (final (i, day) in feed.days.indexed) ...[
                    if (i > 0) const SizedBox(height: 24),
                    _GroupLabel(day.label),
                    const SizedBox(height: 12),
                    Tiles(
                      [for (final o in day.outings) _card(o)],
                      minWidth: 290,
                    ),
                  ],
                ],
              ),
            ),
          ),
          if (beside)
            SizedBox(
              width: mapWidth,
              child: _FeedMap(
                outings: [...feed.upcoming, ...feed.started],
                activeId: _hoverId ?? _pickedId,
                onPick: _pick,
              ),
            ),
        ],
      ),
    );
  }
}

/// The map beside the wide feed: one pin per outing in the list.
class _FeedMap extends StatelessWidget {
  const _FeedMap({
    required this.outings,
    required this.activeId,
    required this.onPick,
  });

  final List<Outing> outings;

  /// The outing whose pin is navy: the card under the mouse, or the pin
  /// clicked last. Every other pin is gold.
  final String? activeId;
  final ValueChanged<String> onPick;

  @override
  Widget build(BuildContext context) {
    final active = outings.where((o) => o.id == activeId).firstOrNull;
    return Container(
      key: const ValueKey('feed-map'),
      decoration: const BoxDecoration(
        color: AppColors.mapLand,
        border: Border(left: appBorderSide),
      ),
      child: Stack(
        children: [
          FlutterMap(
            options: MapOptions(
              initialCenter: LatLng(campusCenter.lat, campusCenter.lng),
              initialZoom: 14.5,
              backgroundColor: AppColors.mapLand,
            ),
            children: [
              osmTiles(),
              MarkerLayer(
                markers: [
                  // The navy pin is drawn last so it sits on top.
                  for (final o in [
                    ...outings.where((o) => o != active),
                    ?active,
                  ])
                    Marker(
                      point: LatLng(o.lat, o.lng),
                      width: 48,
                      height: 48,
                      child: Tooltip(
                        message: o.what,
                        child: MapPin(
                          selected: o == active,
                          onTap: () => onPick(o.id),
                        ),
                      ),
                    ),
                ],
              ),
            ],
          ),
          const Positioned(right: 10, bottom: 10, child: OsmCredit()),
        ],
      ),
    );
  }
}
