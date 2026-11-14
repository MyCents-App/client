import 'package:firebase_messaging/firebase_messaging.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../config/app_config.dart';
import '../data/api/rest_repository.dart';
import '../data/auth_service.dart';
import '../data/gemini_key_store.dart';
import '../data/mock_repository.dart';
import '../data/push_service.dart';
import '../data/repository.dart';
import '../models/app_user.dart';

/// The one place the backend is chosen.
///
/// With `API_BASE_URL` and `ENGINE_BASE_URL` defined at build time the app
/// talks to the real services; with neither it runs entirely on
/// [MockRepository], so the UI is still demonstrable with no backend, no
/// network and no GPU. See [AppConfig] for the --dart-define flags.
final repositoryProvider = Provider<MyCentsRepository>((ref) {
  if (AppConfig.useRealBackend) {
    final repo = RestApiRepository(geminiKey: ref.read(geminiKeyStoreProvider));
    ref.onDispose(repo.dispose);
    return repo;
  }
  return MockRepository();
});

final authServiceProvider = Provider<AuthService>((ref) => AuthService());

final geminiKeyStoreProvider = Provider<GeminiKeyStore>((ref) => GeminiKeyStore());

final pushServiceProvider =
    Provider<PushService>((ref) => PushService(FirebaseMessaging.instance));

/// Whether the phone lets MyCents show notifications. Invalidated whenever
/// the app comes back to the foreground, since it can only change in system
/// Settings.
final notificationsAllowedProvider = FutureProvider<bool>(
  (ref) => ref.read(pushServiceProvider).isAllowed(),
);

/// Bumped after any mutation (add/edit/delete expense, confirm receipt,
/// assign split, etc.) so FutureProviders that read from the in-memory
/// store via `ref.watch(dataRevisionProvider)` refetch.
final dataRevisionProvider = StateProvider<int>((ref) => 0);

/// Drop every cached read so one account's data cannot survive into another
/// account's session.
///
/// Call on **both** sign-in and sign-out. `allExpenseItemsProvider`,
/// `receiptsProvider` and `notificationsProvider` are deliberately not
/// `autoDispose` — they are read from several screens and refetching on every
/// navigation is wasteful — so they outlive the widget tree and would
/// otherwise still hold the previous user's rows. Clearing `currentUser` and
/// the Firebase session does not touch them: the token was always correct,
/// the cached ANSWER was not.
///
/// Bumping the revision is the same mechanism every mutation already uses,
/// so any provider that refetches after an edit also refetches here.
void resetSessionCaches(WidgetRef ref) {
  ref.read(dataRevisionProvider.notifier).state++;
}

final currentUserProvider = StateProvider<AppUser?>((ref) => null);
