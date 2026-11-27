import 'package:flutter/foundation.dart';

/// Build-time settings. They come from env.json:
///   flutter run --dart-define-from-file=env.json
/// or one at a time:
///   flutter run --dart-define=START_SIGNED_IN=true
abstract final class AppConfig {
  /// Your Supabase project, e.g. https://abcd1234.supabase.co
  static const supabaseUrl = String.fromEnvironment('SUPABASE_URL');

  /// The project's public key (called "publishable" or "anon" in the
  /// dashboard). It is meant to ship inside the app; what a signed-in
  /// student can do with it is limited by the database's security rules.
  /// Never put the service-role key here.
  static const supabaseKey = String.fromEnvironment('SUPABASE_ANON_KEY');

  /// True when both values above were supplied. Then the app talks to
  /// Supabase; otherwise it runs as a demo on built-in data.
  static bool get hasBackend =>
      supabaseUrl.startsWith('https://') &&
      supabaseKey.isNotEmpty &&
      !supabaseKey.startsWith('PASTE_');

  /// Demo mode only: skip the sign-in and onboarding screens and start as
  /// the demo student. Handy while editing screens.
  static const startSignedIn = bool.fromEnvironment('START_SIGNED_IN');

  /// Where the web build lives once deployed. Invite links copied on phones
  /// use it. Set it to your Vercel URL: --dart-define=APP_URL=https://...
  static const _appUrl = String.fromEnvironment('APP_URL');

  /// Base for links people share ("Copy invite link", "Share").
  static String get linkBase {
    if (_appUrl.isNotEmpty) return _appUrl;
    if (kIsWeb) return Uri.base.origin;
    return 'tagalong://app';
  }

  /// The phone layout is centered in a column at most this wide (a phone's
  /// browser, a narrow window). The website in a laptop-sized window uses
  /// the whole window instead: see lib/widgets/wide.dart.
  static const maxContentWidth = 600.0;
}
