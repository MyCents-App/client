import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../models/date_range.dart';
import '../../models/expense_item.dart';
import '../../providers/data_providers.dart';
import '../../providers/repository_providers.dart';
import '../../theme/app_palette.dart';
import '../../widgets/expense_row.dart';
import '../../widgets/getting_started_card.dart';
import '../../widgets/theme_toggle_button.dart';
import '../../widgets/formatters.dart';

class HomeScreen extends ConsumerWidget {
  const HomeScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final user = ref.watch(currentUserProvider);
    final itemsAsync = ref.watch(allExpenseItemsProvider);
    final unread = ref.watch(unreadNotificationCountProvider);

    return Scaffold(
      appBar: AppBar(
        title: Text('Hi, ${user?.displayName ?? 'there'}'),
        actions: [
          const ThemeToggleButton(),
          IconButton(
            icon: Badge(
              // Badge renders nothing when isLabelVisible is false, so the
              // icon is unchanged when there is nothing waiting.
              isLabelVisible: unread > 0,
              label: Text('$unread'),
              child: const Icon(Icons.notifications_none_rounded),
            ),
            onPressed: () => context.push('/notifications'),
          ),
        ],
      ),
      body: itemsAsync.when(
        loading: () => const Center(child: CircularProgressIndicator()),
        error: (e, st) => Center(child: Text('Something went wrong: $e')),
        data: (items) =>
            _HomeBody(items: items, budget: user?.monthlyBudget ?? 0),
      ),
    );
  }
}

class _HomeBody extends StatelessWidget {
  const _HomeBody({required this.items, required this.budget});

  final List<ExpenseItem> items;
  final double budget;

  @override
  Widget build(BuildContext context) {
    final now = DateTime.now();
    final thisMonth = DateRange.thisMonth(now);
    final prevMonthEnd = DateTime(now.year, now.month, 0);
    final prevMonth = DateRange.thisMonth(prevMonthEnd);

    final thisTotal = items
        .where((i) => thisMonth.contains(i.date))
        .fold(0.0, (s, i) => s + i.price);
    final prevTotal = items
        .where((i) => prevMonth.contains(i.date))
        .fold(0.0, (s, i) => s + i.price);

    String comparison;
    if (prevTotal <= 0) {
      comparison = 'No spending recorded last month';
    } else {
      final pct = ((thisTotal - prevTotal) / prevTotal * 100);
      final more = pct >= 0;
      comparison =
          '${pct.abs().toStringAsFixed(0)}% ${more ? 'more' : 'less'} than last month';
    }

    final grouped = <String, List<ExpenseItem>>{};
    final sorted = [...items]..sort((a, b) => b.date.compareTo(a.date));
    for (final item in sorted.take(60)) {
      final key = Formatters.dayHeader(item.date);
      grouped.putIfAbsent(key, () => []).add(item);
    }

    return RefreshIndicator(
      onRefresh: () async {},
      child: ListView(
        padding: const EdgeInsets.fromLTRB(16, 8, 16, 100),
        children: [
          const GettingStartedCard(),
          Container(
            padding: const EdgeInsets.all(20),
            decoration: BoxDecoration(
              gradient: LinearGradient(
                colors: [context.palette.primary, context.palette.primaryDark],
                begin: Alignment.topLeft,
                end: Alignment.bottomRight,
              ),
              borderRadius: BorderRadius.circular(20),
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const Text(
                  'This month',
                  style: TextStyle(color: Colors.white70, fontSize: 13),
                ),
                const SizedBox(height: 6),
                Text(
                  Formatters.currency(thisTotal),
                  style: const TextStyle(
                    color: Colors.white,
                    fontSize: 30,
                    fontWeight: FontWeight.w800,
                  ),
                ),
                const SizedBox(height: 6),
                Text(
                  comparison,
                  style: const TextStyle(color: Colors.white70, fontSize: 13),
                ),
                if (budget > 0) ...[
                  const SizedBox(height: 16),
                  ClipRRect(
                    borderRadius: BorderRadius.circular(8),
                    child: LinearProgressIndicator(
                      value: (thisTotal / budget).clamp(0, 1),
                      minHeight: 8,
                      backgroundColor: Colors.white24,
                      valueColor: const AlwaysStoppedAnimation(Colors.white),
                    ),
                  ),
                  const SizedBox(height: 6),
                  Text(
                    '${Formatters.currency(thisTotal)} of ${Formatters.currency(budget)} budget',
                    style: const TextStyle(color: Colors.white70, fontSize: 12),
                  ),
                ],
              ],
            ),
          ),
          const SizedBox(height: 24),
          const Text(
            'Recent Transactions',
            style: TextStyle(fontWeight: FontWeight.w700, fontSize: 16),
          ),
          const SizedBox(height: 8),
          if (grouped.isEmpty)
            Padding(
              padding: const EdgeInsets.symmetric(vertical: 40),
              child: Center(
                child: Text(
                  'No transactions yet — tap + to add one.',
                  style: TextStyle(color: context.palette.textSecondary),
                ),
              ),
            )
          else
            for (final entry in grouped.entries) ...[
              Padding(
                padding: const EdgeInsets.only(top: 12, bottom: 4),
                child: Text(
                  entry.key,
                  style: TextStyle(
                    color: context.palette.textSecondary,
                    fontWeight: FontWeight.w600,
                    fontSize: 12.5,
                  ),
                ),
              ),
              Material(
                color: context.palette.surface,
                borderRadius: BorderRadius.circular(16),
                clipBehavior: Clip.antiAlias,
                child: Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 12),
                  child: Column(
                    children: [
                      for (final item in entry.value) ...[
                        ExpenseRow(
                          item: item,
                          // Same editor for every expense; the receipt
                          // behind a scanned one is linked from inside it.
                          onTap: () =>
                              context.push('/manual-entry', extra: item),
                        ),
                        if (item != entry.value.last) const Divider(height: 1),
                      ],
                    ],
                  ),
                ),
              ),
            ],
        ],
      ),
    );
  }
}
