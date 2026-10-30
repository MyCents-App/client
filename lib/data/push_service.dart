import 'dart:async';

import 'package:firebase_messaging/firebase_messaging.dart';

import 'repository.dart';

/// FCM: puts the backend's notifications in the phone's tray.
///
/// The server sends each push with a visible notification payload, so while
/// the app is in the background or closed Android draws it with no code of
/// ours running. In the foreground Android draws nothing; [onForeground] is
/// how the app finds out instead.
///
/// Push is a copy, not the record. Every failure here is swallowed: the
/// notifications list and the bell badge still come from the API.
class PushService {
  PushService(this._messaging);

  final FirebaseMessaging _messaging;
  StreamSubscription<String>? _refresh;

  /// Ask for permission, then register this install with the backend.
  ///
  /// Called each time an account becomes signed in. Re-registering on every
  /// launch is deliberate: it repairs a missed call or a token FCM rotated
  /// while the app was closed.
  Future<void> register(MyCentsRepository repo) async {
    try {
      // Android 13+ shows the system prompt once; after that this returns
      // the stored answer without asking again.
      final settings = await _messaging.requestPermission();
      if (settings.authorizationStatus == AuthorizationStatus.denied) return;

      final token = await _messaging.getToken();
      if (token != null) await repo.registerDeviceToken(token);

      await _refresh?.cancel();
      _refresh = _messaging.onTokenRefresh.listen(
        (t) => repo.registerDeviceToken(t).catchError((_) {}),
      );
    } catch (_) {}
  }

  /// Stop pushing to this phone. Must run BEFORE the Firebase sign-out: the
  /// call is authenticated, and afterwards there is no token to send.
  Future<void> unregister(MyCentsRepository repo) async {
    try {
      await _refresh?.cancel();
      _refresh = null;
      final token = await _messaging.getToken();
      if (token != null) await repo.unregisterDeviceToken(token);
    } catch (_) {}
  }

  /// Pushes that arrive while the app is open.
  Stream<RemoteMessage> get onForeground => FirebaseMessaging.onMessage;

  /// Taps on a tray notification: the one that cold-started the app, if
  /// any, then every later one.
  Future<RemoteMessage?> initialTap() => _messaging.getInitialMessage();
  Stream<RemoteMessage> get onTap => FirebaseMessaging.onMessageOpenedApp;

  /// Where a tapped notification should land — the same place tapping it in
  /// the in-app list goes.
  static String routeFor(RemoteMessage message) {
    final assignmentId = message.data['assignmentId'] as String? ?? '';
    return assignmentId.isEmpty
        ? '/notifications'
        : '/notifications/assignment/$assignmentId';
  }
}
