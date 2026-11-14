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

  /// The token this install last handed the backend, so a [refresh] that
  /// finds nothing new costs no request.
  String? _registered;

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
      if (token != null) await _send(repo, token);
      await _listen(repo);
    } catch (_) {}
  }

  /// Register again WITHOUT asking — on every return to the app.
  ///
  /// The case it exists for: "Don't allow" at the first prompt, then
  /// notifications turned on in system Settings. Android tells the app
  /// nothing about that, and [register] only runs at sign-in, so before this
  /// the phone stayed unregistered — every push to the account was dropped —
  /// until the next sign-in (found on device, 14 Nov 2026).
  Future<void> refresh(MyCentsRepository repo) async {
    try {
      if (!await isAllowed()) return;
      final token = await _messaging.getToken();
      if (token == null || token == _registered) return;
      await _send(repo, token);
      await _listen(repo);
    } catch (_) {}
  }

  /// Whether the phone currently lets MyCents show notifications.
  Future<bool> isAllowed() async {
    final status =
        (await _messaging.getNotificationSettings()).authorizationStatus;
    return status == AuthorizationStatus.authorized ||
        status == AuthorizationStatus.provisional;
  }

  Future<void> _send(MyCentsRepository repo, String token) async {
    await repo.registerDeviceToken(token);
    _registered = token;
  }

  Future<void> _listen(MyCentsRepository repo) async {
    await _refresh?.cancel();
    _refresh = _messaging.onTokenRefresh.listen(
      (t) => _send(repo, t).catchError((_) {}),
    );
  }

  /// Stop pushing to this phone. Must run BEFORE the Firebase sign-out: the
  /// call is authenticated, and afterwards there is no token to send.
  Future<void> unregister(MyCentsRepository repo) async {
    try {
      await _refresh?.cancel();
      _refresh = null;
      _registered = null;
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
