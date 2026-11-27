import 'package:flutter_map/flutter_map.dart';
import 'package:latlong2/latlong.dart';
import 'package:material_ui/material_ui.dart';

import '../theme.dart';
import 'app_icon.dart';

/// OpenStreetMap tiles (no API key).
TileLayer osmTiles() => TileLayer(
      urlTemplate: 'https://tile.openstreetmap.org/{z}/{x}/{y}.png',
      userAgentPackageName: 'edu.berkeley.tagalong.tagalong_app',
    );

/// The credit OpenStreetMap asks every map to show.
class OsmCredit extends StatelessWidget {
  const OsmCredit({super.key});

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
      decoration: BoxDecoration(
        color: AppColors.surface.withValues(alpha: 0.85),
        borderRadius: BorderRadius.circular(6),
      ),
      child: Text(
        '© OpenStreetMap contributors',
        style: AppText.nav.copyWith(fontSize: 10),
      ),
    );
  }
}

/// A map pin. Navy with a gold glyph; the selected one is larger and gold.
class MapPin extends StatelessWidget {
  const MapPin({super.key, this.selected = false, this.onTap});

  final bool selected;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    final size = selected ? 48.0 : 36.0;
    return GestureDetector(
      onTap: onTap,
      child: Container(
        width: size,
        height: size,
        alignment: Alignment.center,
        decoration: BoxDecoration(
          color: selected ? AppColors.gold : AppColors.navy,
          shape: BoxShape.circle,
          border: Border.all(color: AppColors.surface, width: 3),
        ),
        child: selected
            ? const AppIcon(AppIcons.pin22)
            : const AppIcon(AppIcons.pin18, color: AppColors.gold),
      ),
    );
  }
}

/// The small map at the top of an outing page. Not interactive.
class MapPreview extends StatelessWidget {
  const MapPreview({super.key, required this.lat, required this.lng});

  final double lat;
  final double lng;

  @override
  Widget build(BuildContext context) {
    final point = LatLng(lat, lng);
    return ClipRRect(
      borderRadius: BorderRadius.circular(16),
      child: SizedBox(
        height: 130,
        child: Stack(
          children: [
            FlutterMap(
              options: MapOptions(
                initialCenter: point,
                initialZoom: 15.5,
                backgroundColor: AppColors.mapLand,
                interactionOptions:
                    const InteractionOptions(flags: InteractiveFlag.none),
              ),
              children: [osmTiles()],
            ),
            Center(
              child: Container(
                width: 40,
                height: 40,
                alignment: Alignment.center,
                decoration: const BoxDecoration(
                  color: AppColors.navy,
                  shape: BoxShape.circle,
                ),
                child: const AppIcon(AppIcons.pin20),
              ),
            ),
            const Positioned(right: 6, bottom: 6, child: OsmCredit()),
          ],
        ),
      ),
    );
  }
}
