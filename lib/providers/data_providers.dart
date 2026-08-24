import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../models/app_notification.dart';
import '../models/category.dart';
import '../models/date_range.dart';
import '../models/expense_item.dart';
import '../models/health_score.dart';
import '../models/rag_insight.dart';
import '../models/receipt.dart';
import 'repository_providers.dart';

final expenseItemsProvider = FutureProvider.autoDispose
    .family<List<ExpenseItem>, ({DateRange? range, Category? cat})>(
        (ref, args) async {
  ref.watch(dataRevisionProvider);
  final repo = ref.watch(repositoryProvider);
  return repo.getExpenseItems(range: args.range, cat: args.cat);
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
