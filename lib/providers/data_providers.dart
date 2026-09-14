import 'package:flutter/foundation.dart' show immutable;
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../models/app_notification.dart';
import '../models/bill_split.dart';
import '../models/category.dart';
import '../models/date_range.dart';
import '../models/expense_item.dart';
import '../models/health_score.dart';
import '../models/rag_insight.dart';
import '../models/receipt.dart';
import 'repository_providers.dart';

/// The key for [expenseItemsProvider].
///
/// This is a class rather than a record because the filter is a `Set`, and
/// Dart sets compare by IDENTITY — `{foodDining} == {foodDining}` is false.
/// A record key holding one therefore differed on every rebuild, so an
/// autoDispose family handed back a brand-new provider each time, which
/// started loading, rebuilt the widget, and created another. The drill-down
/// list spun forever; the unfiltered case was fine only because `null` does
/// compare equal to itself.
@immutable
class ExpenseQuery {
  const ExpenseQuery({this.range, this.cats});

  final DateRange? range;
  final Set<Category>? cats;

  @override
  bool operator ==(Object other) =>
      other is ExpenseQuery &&
      other.range == range &&
      _sameCats(other.cats, cats);

  @override
  int get hashCode => Object.hash(
        range,
        cats == null ? null : Object.hashAllUnordered(cats!),
      );

  static bool _sameCats(Set<Category>? a, Set<Category>? b) {
    if (identical(a, b)) return true;
    if (a == null || b == null) return false;
    return a.length == b.length && a.containsAll(b);
  }
}

final expenseItemsProvider =
    FutureProvider.autoDispose.family<List<ExpenseItem>, ExpenseQuery>(
        (ref, args) async {
  ref.watch(dataRevisionProvider);
  final repo = ref.watch(repositoryProvider);
  return repo.getExpenseItems(range: args.range, cats: args.cats);
});

final allExpenseItemsProvider = FutureProvider<List<ExpenseItem>>((ref) async {
  ref.watch(dataRevisionProvider);
  final repo = ref.watch(repositoryProvider);
  return repo.getExpenseItems();
});

final receiptsProvider = FutureProvider<List<Receipt>>((ref) async {
  ref.watch(dataRevisionProvider);
  final repo = ref.watch(repositoryProvider);
  return repo.getReceipts();
});

final receiptByIdProvider =
    FutureProvider.autoDispose.family<Receipt, String>((ref, id) async {
  ref.watch(dataRevisionProvider);
  final repo = ref.watch(repositoryProvider);
  return repo.getReceipt(id);
});

final spendingByCategoryProvider = FutureProvider.autoDispose
    .family<Map<Category, double>, DateRange>((ref, range) async {
  ref.watch(dataRevisionProvider);
  final repo = ref.watch(repositoryProvider);
  return repo.spendingByCategory(range);
});

final spendingBySubcategoryProvider = FutureProvider.autoDispose
    .family<Map<String, double>, ({DateRange range, Category category})>((ref, args) async {
  ref.watch(dataRevisionProvider);
  final repo = ref.watch(repositoryProvider);
  return repo.spendingBySubcategory(args.range, args.category);
});

final spendingTrendProvider = FutureProvider.autoDispose
    .family<List<DailyTotal>, DateRange>((ref, range) async {
  ref.watch(dataRevisionProvider);
  final repo = ref.watch(repositoryProvider);
  return repo.spendingTrend(range);
});

final insightProvider =
    FutureProvider.autoDispose.family<RagInsight, DateRange>((ref, range) async {
  // Watch the revision like every other analytics provider. Without it the
  // card computed once per date range and kept that sentence: adding an
  // expense refreshed the donut, the trend and the health score around it
  // while the insight went on describing figures that no longer existed.
  ref.watch(dataRevisionProvider);
  final repo = ref.watch(repositoryProvider);
  return repo.getInsight(range);
});

final healthScoreProvider = FutureProvider.autoDispose
    .family<FinancialHealthScore, DateRange>((ref, range) async {
  ref.watch(dataRevisionProvider);
  final repo = ref.watch(repositoryProvider);
  return repo.getHealthScore(range);
});

final notificationsProvider = FutureProvider<List<AppNotification>>((ref) async {
  ref.watch(dataRevisionProvider);
  final repo = ref.watch(repositoryProvider);
  return repo.getNotifications();
});

/// How many notifications are unread.
///
/// Derived from [notificationsProvider] rather than from the server's
/// /notifications/unread-count, so the badge and the list can never disagree
/// — they are the same data. It inherits that provider's dataRevision watch,
/// so marking one read clears the dot without a manual refresh.
final unreadNotificationCountProvider = Provider<int>((ref) {
  final async = ref.watch(notificationsProvider);
  return async.maybeWhen(
    data: (list) => list.where((n) => !n.isRead).length,
    orElse: () => 0,
  );
});

final splitByIdProvider = FutureProvider.autoDispose.family<BillSplit, String>((ref, id) async {
  ref.watch(dataRevisionProvider);
  final repo = ref.watch(repositoryProvider);
  return repo.getSplit(id);
});

final assignmentProvider = FutureProvider.autoDispose.family<Assignment, String>((ref, id) async {
  ref.watch(dataRevisionProvider);
  final repo = ref.watch(repositoryProvider);
  return repo.getAssignment(id);
});
