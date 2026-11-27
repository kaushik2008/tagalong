import 'dart:async';
import 'dart:math';

import 'package:flutter/foundation.dart';
import 'package:geolocator/geolocator.dart';

class GeoPoint {
  const GeoPoint(this.lat, this.lng);
  final double lat;
  final double lng;
}

/// Sproul Plaza. Where distances are measured from until the student allows
/// their real location, and the default place for an outing with no pin.
const campusCenter = GeoPoint(37.8696, -122.2590);

/// Asks the phone or the browser where it is. [ask] says whether it may show
/// the "Allow location?" prompt. Answers null when it can't or isn't allowed.
typedef PositionFinder = Future<GeoPoint?> Function({required bool ask});

/// Where the user is: "0.4 mi" on cards and the Nearest sort (F4).
///
/// It starts at the middle of campus. [locate] swaps in the real position:
/// device location on phones, browser location on the web, both only with
/// the student's permission. If they say no, it stays at the middle of
/// campus and everything still works.
class LocationService {
  LocationService({PositionFinder? find}) : _find = find ?? _devicePosition;

  final PositionFinder _find;

  GeoPoint current = campusCenter;

  /// True once [current] is the student's real position.
  bool isReal = false;

  /// Looks up the real position. With [ask] false it never shows a prompt:
  /// it only succeeds if permission was already given. Returns whether
  /// [current] is now the real position.
  Future<bool> locate({required bool ask}) async {
    final found = await _find(ask: ask);
    if (found != null) {
      current = found;
      isReal = true;
    }
    return isReal;
  }
}

/// The real lookup, through the geolocator package.
Future<GeoPoint?> _devicePosition({required bool ask}) async {
  try {
    if (!await Geolocator.isLocationServiceEnabled()) return null;
    var permission = await Geolocator.checkPermission();
    if (permission == LocationPermission.denied && ask) {
      permission = await Geolocator.requestPermission();
    }
    final allowed = permission == LocationPermission.whileInUse ||
        permission == LocationPermission.always;
    if (!allowed) return null;
    // Good to about a city block, which is plenty for "0.4 mi".
    const accuracy = LocationAccuracy.medium;
    const wait = Duration(seconds: 10);
    final onAndroid =
        !kIsWeb && defaultTargetPlatform == TargetPlatform.android;
    try {
      final position = await Geolocator.getCurrentPosition(
        locationSettings: onAndroid
            // Android's own location service. Google's would first show a
            // second dialog asking to turn on its "Location Accuracy"
            // setting, which nobody expects from tapping a sort button.
            ? AndroidSettings(
                forceLocationManager: true,
                accuracy: accuracy,
                timeLimit: wait,
              )
            : const LocationSettings(accuracy: accuracy, timeLimit: wait),
      );
      return GeoPoint(position.latitude, position.longitude);
    } on TimeoutException {
      // No fix in time (indoors, say). Where the phone last was will do.
      // Browsers don't keep one.
      final last = kIsWeb
          ? null
          : await Geolocator.getLastKnownPosition(
              forceAndroidLocationManager: onAndroid);
      return last == null ? null : GeoPoint(last.latitude, last.longitude);
    }
  } catch (e) {
    // No location hardware, timed out, or (in tests) no plugin.
    debugPrint('Could not get the location: $e');
    return null;
  }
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
