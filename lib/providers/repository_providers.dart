import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../data/mock_repository.dart';
import '../data/repository.dart';
import '../models/app_user.dart';

final repositoryProvider = Provider<MyCentsRepository>((ref) {
  return MockRepository();
});

/// Bumped after any mutation (add/edit/delete expense, confirm receipt,
/// assign split, etc.) so FutureProviders that read from the in-memory
/// store via `ref.watch(dataRevisionProvider)` refetch.
final dataRevisionProvider = StateProvider<int>((ref) => 0);

final currentUserProvider = StateProvider<AppUser?>((ref) => null);
