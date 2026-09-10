import 'package:flutter_test/flutter_test.dart';
import 'package:mycents/data/mock_repository.dart';
import 'package:mycents/models/category.dart';
import 'package:mycents/models/expense_item.dart';

/// Regression tests for editing an expense's date.
///
/// The date was editable on screen but never saved: `copyWith` did not
/// accept one, and `MockRepository.updateExpenseItem` copied a fixed list of
/// fields that did not include it. Both failed silently — the picker showed
/// the new date, and the old one came back on the next read.
void main() {
  ExpenseItem itemOn(DateTime date) => ExpenseItem(
        id: 'item-1',
        name: 'Coffee',
        price: 60,
        category: Category.foodDining,
        date: date,
        isManual: true,
        matchStep: 0,
        confidence: 1,
      );

  group('ExpenseItem.copyWith', () {
    test('carries a new date', () {
      final original = itemOn(DateTime(2026, 8, 26));
      final moved = original.copyWith(date: DateTime(2026, 9, 3));

      expect(moved.date, DateTime(2026, 9, 3));
    });

    test('keeps the original date when none is given', () {
      final original = itemOn(DateTime(2026, 8, 26));

      expect(original.copyWith(price: 75).date, DateTime(2026, 8, 26));
    });
  });

  group('MockRepository.updateExpenseItem', () {
    test('persists an edited date', () async {
      final repo = MockRepository();
      await repo.signInWithGoogleAccount(
        email: 'a@b.com',
        displayName: 'Tester',
        avatarUrl: null,
      );
      final items = await repo.getExpenseItems();
      final target = items.first;
      final newDate = DateTime(2026, 1, 2);

      await repo.updateExpenseItem(target.copyWith(date: newDate));

      final reread = (await repo.getExpenseItems())
          .firstWhere((i) => i.id == target.id);
      expect(reread.date, newDate);
    });

    test('persists an edited subcategory, which was dropped the same way',
        () async {
      final repo = MockRepository();
      await repo.signInWithGoogleAccount(
        email: 'a@b.com',
        displayName: 'Tester',
        avatarUrl: null,
      );
      final target = (await repo.getExpenseItems()).first;

      await repo.updateExpenseItem(target.copyWith(subCategory: 'Coffee'));

      final reread = (await repo.getExpenseItems())
          .firstWhere((i) => i.id == target.id);
      expect(reread.subCategory, 'Coffee');
    });
  });
}
