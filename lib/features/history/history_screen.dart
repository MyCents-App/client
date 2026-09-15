import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../models/category.dart';
import '../../models/expense_item.dart';
import '../../providers/data_providers.dart';
import '../../theme/app_palette.dart';
import '../../widgets/expense_row.dart';
import '../../widgets/formatters.dart';

class HistoryScreen extends ConsumerStatefulWidget {
  const HistoryScreen({super.key});

  @override
  ConsumerState<HistoryScreen> createState() => _HistoryScreenState();
}

class _HistoryScreenState extends ConsumerState<HistoryScreen> {
  final _searchController = TextEditingController();
  String _query = '';
  /// Categories to include. Empty means no category filter at all — an
  /// empty selection is "show everything", not "show nothing".
  final Set<Category> _categoryFilter = {};
  DateTimeRange? _dateFilter;

  @override
  void dispose() {
    _searchController.dispose();
    super.dispose();
  }

  Future<void> _pickDateRange() async {
    final now = DateTime.now();
    final picked = await showDateRangePicker(
      context: context,
      firstDate: DateTime(now.year - 1),
      lastDate: now,
      initialDateRange: _dateFilter,
    );
    if (picked != null) setState(() => _dateFilter = picked);
  }

  @override
  Widget build(BuildContext context) {
    final itemsAsync = ref.watch(allExpenseItemsProvider);

    return Scaffold(
      appBar: AppBar(title: const Text('History')),
      body: Column(
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 8, 16, 8),
            child: TextField(
              controller: _searchController,
              onChanged: (v) => setState(() => _query = v),
              decoration: InputDecoration(
                hintText: 'Search merchant or item',
                prefixIcon: const Icon(Icons.search),
                suffixIcon: _query.isEmpty
                    ? null
                    : IconButton(
                        icon: const Icon(Icons.clear),
                        onPressed: () {
                          _searchController.clear();
                          setState(() => _query = '');
                        },
                      ),
              ),
            ),
          ),
          SizedBox(
            height: 40,
            child: ListView(
              scrollDirection: Axis.horizontal,
              padding: const EdgeInsets.symmetric(horizontal: 16),
              children: [
                FilterChip(
                  label: Text(
                    _dateFilter == null
                        ? 'Date range'
                        : '${Formatters.date(_dateFilter!.start)} - ${Formatters.date(_dateFilter!.end)}',
                  ),
                  selected: _dateFilter != null,
                  onSelected: (_) => _pickDateRange(),
                  avatar: const Icon(Icons.date_range, size: 16),
                ),
                if (_dateFilter != null)
                  IconButton(
                    icon: const Icon(Icons.close, size: 16),
                    onPressed: () => setState(() => _dateFilter = null),
                  ),
                const SizedBox(width: 4),
                // FilterChip, not ChoiceChip: several categories can be
                // active at once, and ChoiceChip's whole contract is that
                // only one may be.
                if (_categoryFilter.isNotEmpty)
                  Padding(
                    padding: const EdgeInsets.only(right: 8),
                    child: ActionChip(
                      avatar: const Icon(Icons.clear, size: 15),
                      label: Text('Clear (${_categoryFilter.length})'),
                      onPressed: () => setState(_categoryFilter.clear),
                    ),
                  ),
                for (final cat in Category.values)
                  Padding(
                    padding: const EdgeInsets.only(right: 8),
                    child: FilterChip(
                      label: Text(cat.label),
                      selected: _categoryFilter.contains(cat),
                      onSelected: (sel) => setState(() {
                        if (sel) {
                          _categoryFilter.add(cat);
                        } else {
                          _categoryFilter.remove(cat);
                        }
                      }),
                      avatar: Icon(cat.icon, size: 15, color: cat.colorIn(context)),
                    ),
                  ),
              ],
            ),
          ),
          const SizedBox(height: 4),
          Expanded(
            child: itemsAsync.when(
              loading: () => const Center(child: CircularProgressIndicator()),
              error: (e, st) => Center(child: Text('Error: $e')),
              data: (items) {
                var filtered = items.where((i) {
                  if (_categoryFilter.isNotEmpty &&
                      !_categoryFilter.contains(i.category)) {
                    return false;
                  }
                  if (_dateFilter != null) {
                    final d = DateTime(i.date.year, i.date.month, i.date.day);
                    final start = DateTime(
                      _dateFilter!.start.year,
                      _dateFilter!.start.month,
                      _dateFilter!.start.day,
                    );
                    final end = DateTime(
                      _dateFilter!.end.year,
                      _dateFilter!.end.month,
                      _dateFilter!.end.day,
                    );
                    if (d.isBefore(start) || d.isAfter(end)) return false;
                  }
                  if (_query.trim().isNotEmpty) {
                    final q = _query.trim().toLowerCase();
                    // Either language: a user reading English types "egg",
                    // not "ไข่".
                    if (!i.name.toLowerCase().contains(q) &&
                        !(i.nameEn?.toLowerCase().contains(q) ?? false)) {
                      return false;
                    }
                  }
                  return true;
                }).toList();

                if (filtered.isEmpty) {
                  return Center(
                    child: Text(
                      'No transactions match your filters.',
                      style: TextStyle(color: context.palette.textSecondary),
                    ),
                  );
                }

                final grouped = <String, List<ExpenseItem>>{};
                for (final item in filtered) {
                  final key = Formatters.dayHeader(item.date);
                  grouped.putIfAbsent(key, () => []).add(item);
                }

                return ListView(
                  padding: const EdgeInsets.fromLTRB(16, 4, 16, 100),
                  children: [
                    for (final entry in grouped.entries) ...[
                      Padding(
                        padding: const EdgeInsets.only(top: 14, bottom: 4),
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
                                  // Editing an EXPENSE is the same job
                                  // whether it came from a receipt or was
                                  // typed in, so both open the same editor.
                                  // The receipt behind it stays reachable
                                  // from a link inside that screen.
                                  onTap: () => context.push(
                                    '/manual-entry',
                                    extra: item,
                                  ),
                                ),
                                if (item != entry.value.last)
                                  const Divider(height: 1),
                              ],
                            ],
                          ),
                        ),
                      ),
                    ],
                  ],
                );
              },
            ),
          ),
        ],
      ),
    );
  }
}
