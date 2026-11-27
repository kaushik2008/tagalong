import 'package:flutter_map/flutter_map.dart';
import 'package:go_router/go_router.dart';
import 'package:latlong2/latlong.dart';
import 'package:material_ui/material_ui.dart';

import '../data/feed_filters.dart';
import '../data/repo_scope.dart';
import '../services/location.dart';
import '../theme.dart';
import '../widgets/app_icon.dart';
import '../widgets/outing_card.dart';
import '../widgets/outing_map.dart';
import '../widgets/pick_chip.dart';
import 'feed.dart';

/// 10 Map  ·  /map
/// The same outings as the feed, as pins. Tap a pin to see its card.
class MapScreen extends StatefulWidget {
  const MapScreen({super.key});

  @override
  State<MapScreen> createState() => _MapScreenState();
}

class _MapScreenState extends State<MapScreen> {
  String? _selectedId;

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
    final selected = outings.where((o) => o.id == _selectedId).firstOrNull ??
        outings.firstOrNull;

    return Scaffold(
      backgroundColor: AppColors.mapLand,
      body: Stack(
        children: [
          FlutterMap(
            options: MapOptions(
              initialCenter: selected == null
                  ? LatLng(campusCenter.lat, campusCenter.lng)
                  : LatLng(selected.lat, selected.lng),
              initialZoom: 14.5,
              backgroundColor: AppColors.mapLand,
            ),
            children: [
              osmTiles(),
              MarkerLayer(
                markers: [
                  // The selected pin is drawn last so it sits on top.
                  for (final o in [
                    ...outings.where((o) => o != selected),
                    ?selected,
                  ])
                    Marker(
                      point: LatLng(o.lat, o.lng),
                      width: 48,
                      height: 48,
                      child: Center(
                        child: MapPin(
                          selected: o == selected,
                          onTap: () => setState(() => _selectedId = o.id),
                        ),
                      ),
                    ),
                ],
              ),
            ],
          ),
          SafeArea(
            bottom: false,
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const SizedBox(height: 12),
                ChipScroller(
                  inset: 16,
                  children: [...timeChips(filters), ...categoryChips(filters)],
                ),
                const SizedBox(height: 12),
                Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 16),
                  child: Row(
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    children: [
                      Material(
                        color: AppColors.surface,
                        shape: const StadiumBorder(
                          side: BorderSide(color: AppColors.border),
                        ),
                        clipBehavior: Clip.antiAlias,
                        child: InkWell(
                          onTap: () => context.go('/'),
                          child: Padding(
                            padding: const EdgeInsets.symmetric(
                                horizontal: 12, vertical: 8),
                            child: Row(
                              mainAxisSize: MainAxisSize.min,
                              children: [
                                const AppIcon(AppIcons.list),
                                const SizedBox(width: 6),
                                Text(
                                  'List',
                                  style: AppText.smallStrong
                                      .copyWith(color: AppColors.navy),
                                ),
                              ],
                            ),
                          ),
                        ),
                      ),
                      const OsmCredit(),
                    ],
                  ),
                ),
              ],
            ),
          ),
          Positioned(
            left: 20,
            right: 20,
            bottom: 16,
            child: selected != null
                ? OutingCardView(selected, elevated: true)
                : Container(
                    padding: const EdgeInsets.all(16),
                    decoration: BoxDecoration(
                      color: AppColors.surface,
                      borderRadius: BorderRadius.circular(16),
                      border: Border.all(color: AppColors.border),
                    ),
                    child: Text(
                      'No outings match those filters.',
                      style: AppText.small,
                    ),
                  ),
          ),
        ],
      ),
    );
  }
}
