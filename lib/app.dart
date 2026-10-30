import 'dart:async';

import 'package:firebase_messaging/firebase_messaging.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'data/push_service.dart';
import 'providers/repository_providers.dart';
import 'providers/theme_provider.dart';
import 'routing/app_router.dart';
import 'theme/app_theme.dart';

class MyCentsApp extends ConsumerStatefulWidget {
  const MyCentsApp({super.key});

  @override
  ConsumerState<MyCentsApp> createState() => _MyCentsAppState();
}

class _MyCentsAppState extends ConsumerState<MyCentsApp> {
  final _messenger = GlobalKey<ScaffoldMessengerState>();
  final _subscriptions = <StreamSubscription<RemoteMessage>>[];

  /// A tapped notification that arrived before anyone was signed in — the
  /// cold-start case, where the app opens on /login. Opened once the session
  /// is restored, on top of home, so Back still lands somewhere sensible.
  String? _pendingRoute;

  @override
  void initState() {
    super.initState();
    final push = ref.read(pushServiceProvider);
    _subscriptions
      ..add(push.onForeground.listen(_onForeground))
      ..add(push.onTap.listen(_open));
    push.initialTap().then((m) {
      if (m != null) _open(m);
    });
  }

  @override
  void dispose() {
    for (final s in _subscriptions) {
      s.cancel();
    }
    super.dispose();
  }

  void _open(RemoteMessage message) {
    final route = PushService.routeFor(message);
    if (ref.read(currentUserProvider) == null) {
      _pendingRoute = route;
      return;
    }
    // The tray tap usually means the list is stale too.
    ref.read(dataRevisionProvider.notifier).state++;
    ref.read(routerProvider).push(route);
  }

  /// Android draws nothing for a push while the app is open, so refresh the
  /// bell and say it here instead.
  void _onForeground(RemoteMessage message) {
    ref.read(dataRevisionProvider.notifier).state++;
    final body = message.notification?.body;
    if (body == null) return;
    _messenger.currentState?.showSnackBar(
      SnackBar(
        content: Text(body),
        action: SnackBarAction(label: 'View', onPressed: () => _open(message)),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    ref.listen(currentUserProvider, (previous, next) {
      if (next == null || next.uid == previous?.uid) return;
      ref.read(pushServiceProvider).register(ref.read(repositoryProvider));
      final pending = _pendingRoute;
      if (pending != null) {
        _pendingRoute = null;
        // After the frame: sign-in sets the user and THEN goes to /home, and
        // a push before that would be replaced by it.
        WidgetsBinding.instance.addPostFrameCallback(
          (_) => ref.read(routerProvider).push(pending),
        );
      }
    });

    final router = ref.watch(routerProvider);
    final themeMode = ref.watch(themeModeProvider);
    return MaterialApp.router(
      title: 'MyCents',
      debugShowCheckedModeBanner: false,
      scaffoldMessengerKey: _messenger,
      theme: AppTheme.light,
      darkTheme: AppTheme.dark,
      themeMode: themeMode,
      routerConfig: router,
    );
  }
}
