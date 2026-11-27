import 'dart:async';

import 'package:firebase_core/firebase_core.dart';
import 'package:firebase_messaging/firebase_messaging.dart';
import 'package:flutter/foundation.dart';

import '../data/repo.dart';

/// Phone notifications (F12), through Firebase Cloud Messaging.
///
/// How it fits together:
///   1. This registers the phone with Firebase and gets a token for it.
///   2. The token is saved on the student's row (set_push_token).
///   3. When someone shares an outing, the notify-outing Edge Function sends
///      a message to each recipient's token, and the phone shows it.
///   4. Tapping the notification opens that outing.
///
/// Android only for now. It needs android/app/google-services.json from the
/// Firebase console; without it this does nothing and the inbox in the app is
/// how alerts are seen. iPhone needs a Mac and Apple's developer program; the
/// web shows alerts in the inbox.
class PushService {
  static bool get supported =>
      !kIsWeb && defaultTargetPlatform == TargetPlatform.android;

  /// Call once at startup. [openOuting] is called with an outing id when the
  /// student taps a notification.
  static Future<void> start({
    required Repo repo,
    required void Function(String outingId) openOuting,
  }) async {
    if (!supported || repo.isDemo) return;

    try {
      // Reads the settings that google-services.json put into the app.
      await Firebase.initializeApp();
    } catch (e) {
      debugPrint('Phone notifications are off: Firebase is not set up ($e)');
      return;
    }
    final messaging = FirebaseMessaging.instance;

    // Tell the server where to reach this student, once they are signed in.
    Future<void> register() async {
      if (!repo.signedIn) return;
      try {
        // On Android 13 and later this shows the "Allow notifications?" prompt.
        final permission = await messaging.requestPermission();
        if (permission.authorizationStatus == AuthorizationStatus.denied) {
          return;
        }
        // The registration token is what the notify-outing function sends
        // to (the `token` field of Firebase's send API). The package now
        // also offers a newer installation-id scheme; this app and its
        // server use tokens on both ends, so that is what is asked for.
        // ignore: deprecated_member_use
        final token = await messaging.getToken();
        if (token != null) await repo.setPushToken(token);
      } catch (e) {
        debugPrint('Could not register for phone notifications: $e');
      }
    }

    repo.session.addListener(register);
    await register();

    // Firebase occasionally replaces the token.
    // ignore: deprecated_member_use
    messaging.onTokenRefresh.listen((token) async {
      if (!repo.signedIn) return;
      try {
        await repo.setPushToken(token);
      } catch (e) {
        debugPrint('Could not save the new push token: $e');
      }
    });

    // Arrived while the app is open: Android shows nothing on its own, so
    // reload and let the bell on the feed show it.
    FirebaseMessaging.onMessage.listen((_) => repo.refresh());

    // The student tapped a notification, with the app in the background...
    void open(RemoteMessage message) {
      final outingId = message.data['outing_id'];
      if (outingId is String && outingId.isNotEmpty) openOuting(outingId);
    }

    FirebaseMessaging.onMessageOpenedApp.listen(open);
    // ...or with the app closed, which is what started it.
    final first = await messaging.getInitialMessage();
    if (first != null) open(first);
  }
}
