import 'category.dart';

/// A single line-item expense. May belong to a [Receipt] (scanned) or stand
/// alone (manually entered).
class ExpenseItem {
  ExpenseItem({
    required this.id,
    this.receiptId,
    required this.name,
    required this.price,
    required this.category,
    this.subCategory = otherSubcategory,
    required this.date,
    this.matchStep = 6,
    this.confidence = 0.0,
    this.isManual = false,
    this.isCorrected = false,
  });

  final String id;
  final String? receiptId;
  String name;
  double price;
  Category category;

  /// Second-level tag within [category], one of `category.subcategories`
  /// (or [otherSubcategory]). Drives the Analytics drill-down.
  String subCategory;

  final DateTime date;

  /// Which stage of the fake matching pipeline resolved this item (1 = exact
  /// rule match ... 6 = no match, needs user input).
  int matchStep;

  /// Confidence score in [0, 1] from the fake categorization step.
  double confidence;

  final bool isManual;
  bool isCorrected;

  /// Items resolved automatically with reasonable confidence.
  bool get isAutoCategorized => !isManual && matchStep <= 5 && confidence >= 0.55;

  /// True once the user has picked/confirmed a category by hand, regardless
  /// of what the matching pipeline originally decided.
  bool get isUserSet => isManual || isCorrected;

  bool get needsInput => !isAutoCategorized && !isUserSet;

  ExpenseItem copyWith({
    String? name,
    double? price,
    Category? category,
    String? subCategory,
    int? matchStep,
    double? confidence,
    bool? isCorrected,
  }) {
    return ExpenseItem(
      id: id,
      receiptId: receiptId,
      name: name ?? this.name,
      price: price ?? this.price,
      category: category ?? this.category,
      subCategory: subCategory ?? this.subCategory,
      date: date,
      matchStep: matchStep ?? this.matchStep,
      confidence: confidence ?? this.confidence,
      isManual: isManual,
      isCorrected: isCorrected ?? this.isCorrected,
    );
  }
}
