import 'package:flutter_test/flutter_test.dart';
import 'package:mycents/models/app_notification.dart';
import 'package:mycents/data/api/mappers.dart';
import 'package:mycents/models/category.dart';
import 'package:mycents/models/receipt.dart';

/// Contract tests against real backend/engine payloads.
///
/// These are copied from actual responses, not invented, so they fail if
/// either service changes shape.
void main() {
  group('money', () {
    test('parses the string form Postgres numeric sends', () {
      // numeric(12,2) serializes as a STRING. Both sides keep it that way on
      // purpose: binary floats cannot represent 0.1, so item prices stop
      // summing to the receipt total after enough additions.
      expect(Mappers.money('18.00'), 18.0);
      expect(Mappers.money('1234.56'), 1234.56);
    });

    test('tolerates a number, in case a field is ever sent unquoted', () {
      expect(Mappers.money(18), 18.0);
      expect(Mappers.money(18.5), 18.5);
    });

    test('null and garbage become zero rather than throwing', () {
      expect(Mappers.money(null), 0.0);
      expect(Mappers.money('n/a'), 0.0);
    });
  });

  group('category', () {
    test('every Dart category round-trips through its backend label', () {
      // This is what migration 0002 bought: renaming the Postgres enum value
      // 'Bills' to 'Bills & Utilities' means no mapping table is needed here.
      for (final c in Category.values) {
        expect(Mappers.categoryOrNull(c.label), c,
            reason: '${c.label} did not map back to $c');
      }
    });

    test('Bills & Utilities specifically', () {
      expect(Mappers.categoryOrNull('Bills & Utilities'),
          Category.billsUtilities);
      // The pre-0002 spelling must NOT silently resolve.
      expect(Mappers.categoryOrNull('Bills'), isNull);
    });

    test('unknown label is null, not a wrong guess', () {
      expect(Mappers.categoryOrNull('Pet Supplies'), isNull);
      expect(Mappers.categoryOrNull(null), isNull);
    });
  });

  group('expense item', () {
    test('a null category forces the review path', () {
      // The backend returns category:null for stage-6 items (migration 0004).
      // ExpenseItem.category is non-nullable, so a placeholder is used — but
      // needsInput MUST be true or the item silently enters the user's
      // spending with a category nobody chose.
      final item = Mappers.expenseItem({
        'id': 'a', 'name': 'Chix Parm Sandwich', 'price': '89.00',
        'category': null, 'subcategory': null,
        'pipelineStep': 6, 'pipelineConfidence': null,
        'isManual': false, 'isUserCorrected': false,
        'createdAt': '2026-09-02T10:00:00Z',
      });
      expect(item.needsInput, isTrue);
      expect(item.matchStep, 6);
      expect(item.confidence, 0);
    });

    test('a resolved category does not need input', () {
      final item = Mappers.expenseItem({
        'id': 'b', 'name': 'มาม่า', 'price': '18.00',
        'category': 'Food & Dining', 'subcategory': 'Snacks',
        'pipelineStep': 3, 'pipelineConfidence': '0.8000',
        'isManual': false, 'isUserCorrected': false,
        'createdAt': '2026-09-02T10:00:00Z',
      });
      expect(item.needsInput, isFalse);
      expect(item.category, Category.foodDining);
      expect(item.confidence, 0.8);
    });
  });

  group('receipt', () {
    test('maps a /receipts/categorize response', () {
      final receipt = Mappers.receipt({
        'id': 'r1', 'shopName': '7-Eleven', 'receiptDate': '2026-09-02',
        'totalAmount': '46.01', 'taxAmount': '3.01', 'basketDiscount': null,
        'currency': 'THB', 'status': 'categorization_review', 'mode': 'short',
        'createdAt': '2026-09-02T10:00:00Z',
        'items': [
          {'id': 'i1', 'name': 'มาม่า', 'price': '18.00',
           'category': 'Food & Dining', 'pipelineStep': 3,
           'pipelineConfidence': '0.8000', 'needsReview': false,
           'isUserCorrected': false},
          {'id': 'i2', 'name': 'BOX COB', 'price': '25.00',
           'category': null, 'pipelineStep': 6,
           'pipelineConfidence': null, 'needsReview': true,
           'isUserCorrected': false},
        ],
      });

      expect(receipt.shopName, '7-Eleven');
      expect(receipt.status, ReceiptStatus.needsReview);
      expect(receipt.tax, 3.01);
      expect(receipt.items.length, 2);
      expect(receipt.items.where((i) => i.needsInput).length, 1);
      // Subtotal is derived from the items, since the server does not store it.
      expect(receipt.subtotal, 43.0);
    });

    test('a confirmed receipt reports as confirmed', () {
      final receipt = Mappers.receipt({
        'id': 'r2', 'shopName': 'KFC', 'status': 'confirmed',
        'totalAmount': '100.00', 'createdAt': '2026-09-02T10:00:00Z',
        'items': const [],
      });
      expect(receipt.status, ReceiptStatus.confirmed);
    });
  });

  group('split', () {
    test('members are derived from the assignments', () {
      final split = Mappers.split({
        'id': 's1', 'receiptId': 'r1', 'createdBy': 'alice',
        'status': 'pending', 'createdAt': '2026-09-02T10:00:00Z',
        'assignments': [
          {'id': 'a1', 'itemId': 'i1', 'itemName': 'Suki Set',
           'merchantName': 'MK', 'assigneeUserId': 'bob',
           'assigneeEmail': 'bob@test.com', 'assigneeName': 'Bob',
           'shareAmount': '200.00', 'responseStatus': 'pending'},
          // Same person, second item — must not appear twice as a member.
          {'id': 'a2', 'itemId': 'i2', 'itemName': 'Iced Tea',
           'merchantName': 'MK', 'assigneeUserId': 'bob',
           'assigneeEmail': 'bob@test.com', 'assigneeName': 'Bob',
           'shareAmount': '50.00', 'responseStatus': 'accepted'},
        ],
      });

      expect(split.members.length, 1);
      expect(split.members.single.displayName, 'Bob');
      expect(split.itemAssignments.length, 2);
      expect(split.totalFor('bob'), 250.0);
      // splitId is threaded onto each assignment so the UI can act on one
      // without carrying the split around.
      expect(split.itemAssignments.every((a) => a.splitId == 's1'), isTrue);
    });
  });

  group('notification text', () {
    test('a split notification names every item shared', () {
      expect(
        Mappers.notificationText(NotificationType.splitCreated, {
          'actorName': 'Milo',
          'merchantName': 'Makro',
          'itemSummary': 'Coke and Chips',
        }),
        'Milo shared Coke and Chips with you from Makro.',
      );
    });

    test('a manual expense does not read "Dinner from Dinner"', () {
      expect(
        Mappers.notificationText(NotificationType.splitCreated, {
          'actorName': 'Milo',
          'merchantName': 'Dinner',
          'itemSummary': 'Dinner',
        }),
        'Milo shared Dinner with you.',
      );
    });
  });
}
