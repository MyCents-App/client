import 'expense_item.dart';

enum ReceiptStatus { processing, needsReview, confirmed }

class Receipt {
  Receipt({
    required this.id,
    required this.shopName,
    required this.date,
    this.ocrEngine = 'Surya',
    required this.status,
    required this.subtotal,
    required this.tax,
    required this.total,
    required this.imageAssetPath,
    required this.items,
  });

  final String id;
  final String shopName;
  final DateTime date;
  final String ocrEngine;
  ReceiptStatus status;
  final double subtotal;
  final double tax;
  final double total;
  final String imageAssetPath;
  final List<ExpenseItem> items;
}
