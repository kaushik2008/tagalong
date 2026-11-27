import 'dart:math';

class GeoPoint {
  const GeoPoint(this.lat, this.lng);
  final double lat;
  final double lng;
}

/// Sproul Plaza. Used for "0.4 mi" on cards and the Nearest sort.
const campusCenter = GeoPoint(37.8696, -122.2590);

/// Where the user is. This version always answers with the middle of campus.
/// To use the real position (device location on phones, browser location on
/// the web), add the `geolocator` package and set [current] from it after
/// asking for permission.
class LocationService {
  GeoPoint current = campusCenter;
}

/// Straight-line distance in miles.
double milesBetween(GeoPoint a, GeoPoint b) {
  const earthRadiusMiles = 3958.8;
  double rad(double deg) => deg * pi / 180;
  final dLat = rad(b.lat - a.lat);
  final dLng = rad(b.lng - a.lng);
  final h = sin(dLat / 2) * sin(dLat / 2) +
      cos(rad(a.lat)) * cos(rad(b.lat)) * sin(dLng / 2) * sin(dLng / 2);
  return 2 * earthRadiusMiles * asin(sqrt(h));
}
