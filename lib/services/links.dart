import 'package:flutter/foundation.dart';
import 'package:url_launcher/url_launcher.dart';

/// Opens web pages outside the app: the phone's browser (or the Instagram,
/// LinkedIn... app when it is installed), a new tab on the website.
abstract final class Links {
  /// False when nothing on the device could open it.
  /// A variable so tests can see what would have been opened.
  static Future<bool> Function(Uri link) open = _launch;

  static Future<bool> _launch(Uri link) async {
    try {
      return await launchUrl(
        link,
        mode: LaunchMode.externalApplication,
        webOnlyWindowName: '_blank',
      );
    } catch (e) {
      debugPrint('Could not open $link: $e');
      return false;
    }
  }
}
