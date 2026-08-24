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
      imageAssetPath: 'assets/receipts/receipt_mcdonalds.png',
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
      imageAssetPath: 'assets/receipts/receipt_7eleven.png',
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
      imageAssetPath: 'assets/receipts/receipt_lotus.png',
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
      imageAssetPath: 'assets/receipts/receipt_cafeamazon.png',
      items: items,
    );
  }
}
