import 'package:flutter/material.dart';

import '../models/expense_item.dart';
import '../theme/app_palette.dart';
import 'expense_row.dart';

/// Expenses grouped under day headers, each day drawn as one rounded card.
///
/// Built lazily: every header and every row is its own list entry, so only
/// what is on screen gets built and laid out. The old version put each day
/// in a Column inside a plain ListView, which built every expense the user
/// has before the first frame and made Home and History stutter on scroll.
/// The card is still one card visually — each row paints its own slice of
/// it, rounding only the top of the first row and the bottom of the last.
class GroupedExpenseList extends StatelessWidget {
  GroupedExpenseList({
    super.key,
    required Map<String, List<ExpenseItem>> groups,
    required this.onTap,
    this.leading = const [],
    this.padding,
    this.headerTopPadding = 12,
  }) : _entries = _flatten(groups);

  /// Widgets above the first day, scrolled with the list.
  final List<Widget> leading;
  final void Function(ExpenseItem item) onTap;
  final EdgeInsetsGeometry? padding;
  final double headerTopPadding;
  final List<_Entry> _entries;

  static List<_Entry> _flatten(Map<String, List<ExpenseItem>> groups) {
    final out = <_Entry>[];
    for (final MapEntry(key: day, value: items) in groups.entries) {
      out.add(_Header(day));
      for (var i = 0; i < items.length; i++) {
        out.add(_Row(items[i], first: i == 0, last: i == items.length - 1));
      }
    }
    return out;
  }

  @override
  Widget build(BuildContext context) {
    return ListView.builder(
      padding: padding,
      itemCount: leading.length + _entries.length,
      itemBuilder: (context, index) {
        if (index < leading.length) return leading[index];
        return switch (_entries[index - leading.length]) {
          _Header(:final day) => Padding(
            padding: EdgeInsets.only(top: headerTopPadding, bottom: 4),
            child: Text(
              day,
              style: TextStyle(
                color: context.palette.textSecondary,
                fontWeight: FontWeight.w600,
                fontSize: 12.5,
              ),
            ),
          ),
          _Row(:final item, :final first, :final last) => Material(
            color: context.palette.surface,
            borderRadius: BorderRadius.vertical(
              top: first ? const Radius.circular(16) : Radius.zero,
              bottom: last ? const Radius.circular(16) : Radius.zero,
            ),
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 12),
              child: Column(
                children: [
                  ExpenseRow(item: item, onTap: () => onTap(item)),
                  if (!last) const Divider(height: 1),
                ],
              ),
            ),
          ),
        };
      },
    );
  }
}

sealed class _Entry {
  const _Entry();
}

class _Header extends _Entry {
  const _Header(this.day);
  final String day;
}

class _Row extends _Entry {
  const _Row(this.item, {required this.first, required this.last});
  final ExpenseItem item;
  final bool first;
  final bool last;
}
