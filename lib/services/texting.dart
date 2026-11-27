import 'package:flutter/foundation.dart';
import 'package:url_launcher/url_launcher.dart';

/// Free-mode texting (F12). When the server has no texting account, the
/// host's own phone sends the invitations: the Messages app opens with the
/// people who chose text messages already filled in, and the host taps Send.

/// True on phones (a phone's browser included), where a "text these people"
/// link opens Messages. A laptop has nothing to open.
bool get canTextFromThisDevice =>
    defaultTargetPlatform == TargetPlatform.android ||
    defaultTargetPlatform == TargetPlatform.iOS;

/// The link that opens Messages with [phones] and [body] filled in.
/// iPhones and Android phones write the list of numbers differently.
Uri smsLink(List<String> phones, String body, {TargetPlatform? platform}) {
  final iPhone = (platform ?? defaultTargetPlatform) == TargetPlatform.iOS;
  // encodeComponent, so a space arrives as a space and not as "+".
  final text = Uri.encodeComponent(body);
  final numbers = phones.join(',');
  return Uri.parse(iPhone
      ? 'sms:/open?addresses=$numbers&body=$text'
      : 'sms:$numbers?body=$text');
}

/// Opens Messages. False if this device has no app for it.
Future<bool> openMessages(List<String> phones, String body) async {
  try {
    return await launchUrl(smsLink(phones, body));
  } catch (e) {
    debugPrint('Could not open Messages: $e');
    return false;
  }
}
