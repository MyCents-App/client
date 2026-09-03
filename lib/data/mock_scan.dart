import 'package:uuid/uuid.dart';

import '../models/category.dart';
import '../models/expense_item.dart';
import '../models/receipt.dart';

const _uuid = Uuid();

/// Pre-baked "extraction" results the fake OCR/categorization pipeline
/// returns after its timer. No image is ever actually read.
class MockScan {
  MockScan._();

  static Receipt buildResult({String? sampleId}) {
    final id = sampleId ?? 'mcdonalds';
    switch (id) {
      case '7eleven':
        return _sevenEleven();
      case 'lotus':
        return _lotus();
      case 'cafeamazon':
        return _cafeAmazon();
      case 'mcdonalds':
      default:
        return _mcDonalds();
    }
  }

  /// Fakes the "extraction" stage: reads the canned items for every photo
  /// the user captured and merges them into one draft, deduping by item
  /// name across photos the way a real multi-page receipt merge would.
  static ExtractionDraft buildDraft({
    required List<String> sampleIds,
    required ReceiptMode mode,
    List<String?>? imagePaths,
  }) {
    final ids = sampleIds.isEmpty ? ['mcdonalds'] : sampleIds;
    final samples = [for (final id in ids) buildResult(sampleId: id)];

    final merged = <String, ExpenseItem>{};
    for (final sample in samples) {
      for (final item in sample.items) {
        merged[item.name.toLowerCase()] = item;
      }
    }
    final items = [
      for (final item in merged.values)
        DraftItem(id: item.id, name: item.name, quantity: 1, price: item.price),
    ];

    final subtotal = items.fold(0.0, (sum, i) => sum + i.price);
    final taxRatio = samples.first.subtotal > 0 ? samples.first.tax / samples.first.subtotal : 0.07;
    final tax = double.parse((subtotal * taxRatio).toStringAsFixed(2));

    return ExtractionDraft(
      sampleIds: ids,
      mode: mode,
      shopName: samples.first.shopName,
      date: samples.first.date,
      items: items,
      total: double.parse((subtotal + tax).toStringAsFixed(2)),
      imageAssetPaths: [
        for (var i = 0; i < ids.length; i++)
          (imagePaths != null && i < imagePaths.length ? imagePaths[i] : null) ??
              'assets/receipts/receipt_${ids[i]}.png',
      ],
    );
  }

  /// Fakes the "categorization" stage against a (possibly user-edited)
  /// extraction draft, matching each item back to its canned category by
  /// name where possible and falling back to "needs review" otherwise.
  static Receipt buildFromDraft(ExtractionDraft draft) {
    final categorized = <String, ExpenseItem>{};
    for (final id in draft.sampleIds) {
      for (final item in buildResult(sampleId: id).items) {
        categorized[item.name.toLowerCase()] = item;
      }
    }

    final receiptId = _uuid.v4();
    final items = <ExpenseItem>[];
    for (final draftItem in draft.items) {
      final match = categorized[draftItem.name.toLowerCase()];
      items.add(ExpenseItem(
        id: draftItem.id,
        receiptId: receiptId,
        name: draftItem.name,
        price: draftItem.price,
        category: match?.category ?? Category.foodDining,
        subCategory: match?.subCategory ?? otherSubcategory,
        date: draft.date,
        matchStep: match?.matchStep ?? 6,
        confidence: match?.confidence ?? 0.3,
      ));
    }

    final subtotal = items.fold(0.0, (sum, i) => sum + i.price);
    final tax = double.parse((draft.total - subtotal).toStringAsFixed(2));

    return Receipt(
      id: receiptId,
      shopName: draft.shopName,
      date: draft.date,
      status: ReceiptStatus.needsReview,
      subtotal: subtotal,
      tax: tax < 0 ? 0 : tax,
      total: draft.total,
      imageAssetPaths: draft.imageAssetPaths,
      mode: draft.mode,
      items: items,
    );
  }

  static Receipt _mcDonalds() {
    final receiptId = _uuid.v4();
    final date = DateTime.now();
    final items = [
      ExpenseItem(
        id: _uuid.v4(),
        receiptId: receiptId,
        name: 'Big Mac Meal',
        price: 175.00,
        category: Category.foodDining,
        subCategory: 'Fast food',
        date: date,
        matchStep: 1,
        confidence: 0.97,
      ),
      ExpenseItem(
        id: _uuid.v4(),
        receiptId: receiptId,
        name: 'Chicken McNuggets (6pc)',
        price: 89.00,
        category: Category.foodDining,
        subCategory: 'Fast food',
        date: date,
        matchStep: 2,
        confidence: 0.93,
      ),
      ExpenseItem(
        id: _uuid.v4(),
        receiptId: receiptId,
        name: 'Iced Coffee',
        price: 55.00,
        category: Category.foodDining,
        subCategory: 'Coffee & café',
        date: date,
        matchStep: 3,
        confidence: 0.88,
      ),
      ExpenseItem(
        id: _uuid.v4(),
        receiptId: receiptId,
        name: 'Apple Pie x2',
        price: 78.00,
        category: Category.foodDining,
        subCategory: 'Bakery & desserts',
        date: date,
        matchStep: 6,
        confidence: 0.31,
      ),
    ];
    return Receipt(
      id: receiptId,
      shopName: "McDonald's",
      date: date,
      status: ReceiptStatus.needsReview,
      subtotal: 397.00,
      tax: 27.79,
      total: 424.79,
      imageAssetPaths: const ['assets/receipts/receipt_mcdonalds.png'],
      items: items,
    );
  }

  static Receipt _sevenEleven() {
    final receiptId = _uuid.v4();
    final date = DateTime.now();
    final items = [
      ExpenseItem(
        id: _uuid.v4(),
        receiptId: receiptId,
        name: 'มาม่า ต้มยำกุ้ง x3',
        price: 19.50,
        category: Category.foodDining,
        subCategory: 'Street food',
        date: date,
        matchStep: 1,
        confidence: 0.95,
      ),
      ExpenseItem(
        id: _uuid.v4(),
        receiptId: receiptId,
        name: 'Bottled Water 600ml x2',
        price: 20.00,
        category: Category.foodDining,
        subCategory: 'Drinks & beverages',
        date: date,
        matchStep: 2,
        confidence: 0.9,
      ),
      ExpenseItem(
        id: _uuid.v4(),
        receiptId: receiptId,
        name: 'Dish Soap Refill',
        price: 45.00,
        category: Category.groceries,
        subCategory: 'Household supplies',
        date: date,
        matchStep: 3,
        confidence: 0.81,
      ),
      ExpenseItem(
        id: _uuid.v4(),
        receiptId: receiptId,
        name: 'Paper Towels',
        price: 39.00,
        category: Category.groceries,
        subCategory: 'Household supplies',
        date: date,
        matchStep: 6,
        confidence: 0.4,
      ),
    ];
    return Receipt(
      id: receiptId,
      shopName: '7-Eleven',
      date: date,
      status: ReceiptStatus.needsReview,
      subtotal: 123.50,
      tax: 8.65,
      total: 132.15,
      imageAssetPaths: const ['assets/receipts/receipt_7eleven.png'],
      items: items,
    );
  }

  static Receipt _lotus() {
    final receiptId = _uuid.v4();
    final date = DateTime.now();
    final items = [
      ExpenseItem(
        id: _uuid.v4(),
        receiptId: receiptId,
        name: 'Fresh Pork Belly 500g',
        price: 89.00,
        category: Category.foodDining,
        subCategory: 'Street food',
        date: date,
        matchStep: 1,
        confidence: 0.94,
      ),
      ExpenseItem(
        id: _uuid.v4(),
        receiptId: receiptId,
        name: 'Eggs (10pcs)',
        price: 52.00,
        category: Category.foodDining,
        subCategory: 'Street food',
        date: date,
        matchStep: 2,
        confidence: 0.9,
      ),
      ExpenseItem(
        id: _uuid.v4(),
        receiptId: receiptId,
        name: 'Laundry Detergent',
        price: 129.00,
        category: Category.groceries,
        subCategory: 'Household supplies',
        date: date,
        matchStep: 3,
        confidence: 0.85,
      ),
      ExpenseItem(
        id: _uuid.v4(),
        receiptId: receiptId,
        name: 'Instant Noodles Pack',
        price: 65.00,
        category: Category.foodDining,
        subCategory: 'Street food',
        date: date,
        matchStep: 4,
        confidence: 0.7,
      ),
      ExpenseItem(
        id: _uuid.v4(),
        receiptId: receiptId,
        name: 'Dishwashing Liquid',
        price: 42.00,
        category: Category.groceries,
        subCategory: 'Household supplies',
        date: date,
        matchStep: 6,
        confidence: 0.35,
      ),
      ExpenseItem(
        id: _uuid.v4(),
        receiptId: receiptId,
        name: 'Fresh Milk 1L x2',
        price: 118.00,
        category: Category.foodDining,
        subCategory: 'Drinks & beverages',
        date: date,
        matchStep: 6,
        confidence: 0.29,
      ),
    ];
    return Receipt(
      id: receiptId,
      shopName: "Lotus's",
      date: date,
      status: ReceiptStatus.needsReview,
      subtotal: 495.00,
      tax: 34.65,
      total: 529.65,
      imageAssetPaths: const ['assets/receipts/receipt_lotus.png'],
      items: items,
    );
  }

  static Receipt _cafeAmazon() {
    final receiptId = _uuid.v4();
    final date = DateTime.now();
    final items = [
      ExpenseItem(
        id: _uuid.v4(),
        receiptId: receiptId,
        name: 'Americano (Hot)',
        price: 55.00,
        category: Category.foodDining,
        subCategory: 'Coffee & café',
        date: date,
        matchStep: 1,
        confidence: 0.96,
      ),
      ExpenseItem(
        id: _uuid.v4(),
        receiptId: receiptId,
        name: 'Croissant',
        price: 45.00,
        category: Category.foodDining,
        subCategory: 'Bakery & desserts',
        date: date,
        matchStep: 6,
        confidence: 0.38,
      ),
    ];
    return Receipt(
      id: receiptId,
      shopName: 'Cafe Amazon',
      date: date,
      status: ReceiptStatus.needsReview,
      subtotal: 100.00,
      tax: 7.00,
      total: 107.00,
      imageAssetPaths: const ['assets/receipts/receipt_cafeamazon.png'],
      items: items,
    );
  }
}
