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
        color: AppColors.surface,
        borderRadius: BorderRadius.circular(6),
      ),
      child: Text(
        '© OpenStreetMap contributors',
        style: AppText.caption.copyWith(fontSize: 10),
      ),
    );
  }
}

/// A map pin: a small white square, or a larger gold one when selected.
class MapPin extends StatelessWidget {
  const MapPin({super.key, this.selected = false, this.onTap});

  final bool selected;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    final size = selected ? 40.0 : 32.0;
    return GestureDetector(
      onTap: onTap,
      child: Center(
        child: Container(
          width: size,
          height: size,
          alignment: Alignment.center,
          decoration: stampDecoration(
            color: selected ? AppColors.primary : AppColors.surface,
            radius: selected ? 12 : 10,
            shadow: AppShadows.sm,
          ),
          child: AppIcon(selected ? AppIcons.pin20 : AppIcons.pin18),
        ),
      ),
    );
  }
}

/// The small map at the top of an outing page. Not interactive.
class MapPreview extends StatelessWidget {
  const MapPreview({
    super.key,
    required this.lat,
    required this.lng,
    this.height = 130,
  });

  final double lat;
  final double lng;
  final double height;

  @override
  Widget build(BuildContext context) {
    final point = LatLng(lat, lng);
    return Container(
      height: height,
      decoration: stampDecoration(color: AppColors.mapLand),
      child: ClipRRect(
        // Inside the 2 px border.
        borderRadius: BorderRadius.circular(14),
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
            const Center(child: MapPin(selected: true)),
            const Positioned(right: 6, bottom: 6, child: OsmCredit()),
          ],
        ),
      ),
    );
  }
}
