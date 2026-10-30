import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mycents/data/api/mappers.dart';
import 'package:mycents/data/mock_repository.dart';
import 'package:mycents/features/review/review_screen.dart';
import 'package:mycents/models/category.dart';
import 'package:mycents/models/expense_item.dart';
import 'package:mycents/models/receipt.dart';
import 'package:mycents/providers/data_providers.dart';
import 'package:mycents/providers/repository_providers.dart';

/// The review screen's one-tap category suggestions: the pipeline's answer
/// selected, the backend's next two guesses dimmed beside it.
///
/// The part worth guarding is the learning loop. Only `isUserSet` items are
/// PATCHed on confirm, and a PATCH writes the item into the shared catalog —
/// so trying a suggestion and going back must leave the item exactly as the
/// pipeline decided it, not marked as the user's correction.
void main() {
  Map<String, dynamic> reviewJson({
    String? category = 'Food & Dining',
    bool needsReview = false,
    Object? alternatives = const [
      {'category': 'Groceries', 'subcategory': 'Meat & seafood'},
      {'category': 'Shopping', 'subcategory': null},
    ],
  }) =>
      {
        'id': 'item-1',
        'name': 'กุ้งผัด',
        'price': '147.00',
        'category': category,
        'subcategory': 'Restaurants',
        'pipelineStep': 4,
        'pipelineConfidence': '0.78',
        'needsReview': needsReview,
        'isUserCorrected': false,
        'categoryAlternatives': alternatives,
      };

  group('Mappers.suggestions', () {
    test('the item\'s own category leads, then the alternatives in order', () {
      final item = Mappers.reviewItem(reviewJson(), DateTime(2026, 10, 23));
      expect(item.suggestions.map((o) => o.category), [
        Category.foodDining,
        Category.groceries,
        Category.shopping,
      ]);
      expect(item.suggestions.first.subCategory, 'Restaurants');
      expect(item.suggestions[1].subCategory, 'Meat & seafood');
      expect(item.suggestions[2].subCategory, otherSubcategory);
    });

    test('an item awaiting review gets none — it keeps the full picker', () {
      final item = Mappers.reviewItem(
          reviewJson(category: null, needsReview: true), DateTime(2026, 10, 23));
      expect(item.suggestions, isEmpty);
    });

    test('no alternatives, or a payload without the key, means no chips', () {
      expect(
          Mappers.reviewItem(reviewJson(alternatives: const []), DateTime(2026))
              .suggestions,
          isEmpty);
      expect(
          Mappers.reviewItem(reviewJson(alternatives: null), DateTime(2026))
              .suggestions,
          isEmpty);
    });

    test('an unknown label is skipped, a repeat is dropped, an off-list '
        'subcategory becomes Other', () {
      final item = Mappers.reviewItem(
          reviewJson(alternatives: const [
            {'category': 'Pets', 'subcategory': null},
            {'category': 'Food & Dining', 'subcategory': 'Fast food'},
            {'category': 'Shopping', 'subcategory': 'Pet supplies'},
          ]),
          DateTime(2026));
      expect(item.suggestions.map((o) => o.category),
          [Category.foodDining, Category.shopping]);
      expect(item.suggestions[1].subCategory, otherSubcategory);
    });
  });

  group('review screen chips', () {
    late ExpenseItem item;

    Future<void> pumpReview(WidgetTester tester) async {
      item = Mappers.reviewItem(reviewJson(), DateTime(2026, 10, 23));
      final receipt = Receipt(
        id: 'r1',
        shopName: 'EMSPHERE Gourmet Market',
        date: DateTime(2026, 10, 23),
        status: ReceiptStatus.needsReview,
        subtotal: 147,
        tax: 0,
        total: 147,
        imageAssetPaths: const [],
        items: [item],
      );
      await tester.pumpWidget(ProviderScope(
        overrides: [
          repositoryProvider.overrideWithValue(MockRepository()),
          receiptByIdProvider.overrideWith((ref, id) async => receipt),
        ],
        child: const MaterialApp(home: ReviewScreen(receiptId: 'r1')),
      ));
      // The receipt resolves first; only then does the body's initState
      // start loading friends behind the mock's delay. Let both land.
      await tester.pumpAndSettle();
      await tester.pump(const Duration(seconds: 1));
      await tester.pumpAndSettle();
    }

    testWidgets('three chips, the pipeline\'s answer selected', (tester) async {
      await pumpReview(tester);
      for (final label in ['Food & Dining', 'Groceries', 'Shopping']) {
        expect(find.text(label), findsOneWidget);
      }
      bool selected(String label) => tester
          .widgetList<Semantics>(find.ancestor(
              of: find.text(label), matching: find.byType(Semantics)))
          .firstWhere((s) => s.properties.selected != null)
          .properties
          .selected!;
      expect(selected('Food & Dining'), isTrue);
      expect(selected('Groceries'), isFalse);
      expect(selected('Shopping'), isFalse);
    });

    testWidgets('tapping a dimmed chip switches, and counts as the user\'s choice',
        (tester) async {
      await pumpReview(tester);
      await tester.tap(find.text('Groceries'));
      await tester.pumpAndSettle();
      expect(item.category, Category.groceries);
      expect(item.subCategory, 'Meat & seafood');
      expect(item.isUserSet, isTrue);
      expect(find.text('Set by you'), findsOneWidget);
    });

    testWidgets('going back to the pipeline\'s answer is not a correction',
        (tester) async {
      await pumpReview(tester);
      await tester.tap(find.text('Shopping'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Food & Dining'));
      await tester.pumpAndSettle();
      expect(item.category, Category.foodDining);
      expect(item.subCategory, 'Restaurants');
      expect(item.isUserSet, isFalse);
    });

    testWidgets('the selected chip still opens the full picker', (tester) async {
      await pumpReview(tester);
      await tester.tap(find.text('Food & Dining'));
      await tester.pumpAndSettle();
      // The sheet lists all eight; Transport is offered by nothing else.
      expect(find.text('Transport'), findsOneWidget);
    });
  });
}
