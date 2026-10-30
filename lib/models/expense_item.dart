import 'category.dart';

/// One category an item could be filed under, with the subcategory that goes
/// with it there.
class CategoryOption {
  const CategoryOption(this.category, [this.subCategory = otherSubcategory]);

  final Category category;
  final String subCategory;
}

/// A single line-item expense. May belong to a [Receipt] (scanned) or stand
/// alone (manually entered).
class ExpenseItem {
  ExpenseItem({
    required this.id,
    this.receiptId,
    required this.name,
    this.nameEn,
    required this.price,
    required this.category,
    this.subCategory = otherSubcategory,
    required this.date,
    this.matchStep = 6,
    this.confidence = 0.0,
    this.isManual = false,
    this.isCorrected = false,
    this.isShare = false,
    this.isDuplicateSuspect = false,
    this.suggestions = const [],
  });

  final String id;
  final String? receiptId;
  String name;

  /// English rendering of [name] for display. [name] is what the receipt
  /// printed and what the backend categorized on; this is only ever shown.
  /// Comes from the server (catalog) when known, else from on-device
  /// translation, else null — in which case the UI falls back to [name].
  String? nameEn;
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

  /// True when this line is a share ACCEPTED from someone else's receipt.
  ///
  /// The underlying row belongs to whoever paid, so the server refuses to
  /// edit it for anybody else (`PATCH /expenses/{id}` 404s). It is genuinely
  /// this user's spending and belongs in their history and totals — it is
  /// just not theirs to change. Note the id on a share line is the
  /// ASSIGNMENT id, not an expense_items id, which is why the PATCH cannot
  /// find it.
  final bool isShare;

  /// This line may be the same purchase as another on the same receipt,
  /// doubled by an overlapping multi-photo capture (migration 0010).
  ///
  /// Set when the names match but the prices disagree — which happens when a
  /// photo cuts between a product's name and its price line, leaving the
  /// model to supply a price from elsewhere. Neither copy can be deleted
  /// safely, so both are flagged and the user decides.
  final bool isDuplicateSuspect;
  bool isCorrected;

  /// The review screen's one-tap choices, best first. The first is what the
  /// pipeline decided when the receipt was categorized; the rest are the
  /// backend's next most likely categories. Empty when there is nothing to
  /// offer — an item awaiting review, or one from history.
  ///
  /// The first entry is kept, rather than read back off [category], so that
  /// going back to it after trying another can be told apart from a
  /// correction: the user did not choose it, the pipeline did.
  final List<CategoryOption> suggestions;

  /// Items resolved automatically with reasonable confidence.
  bool get isAutoCategorized => !isManual && matchStep <= 5 && confidence >= 0.55;

  /// True once the user has picked/confirmed a category by hand, regardless
  /// of what the matching pipeline originally decided.
  bool get isUserSet => isManual || isCorrected;

  bool get needsInput => !isAutoCategorized && !isUserSet;

  ExpenseItem copyWith({
    String? name,
    String? nameEn,
    double? price,
    Category? category,
    String? subCategory,
    DateTime? date,
    int? matchStep,
    double? confidence,
    bool? isCorrected,
  }) {
    return ExpenseItem(
      id: id,
      receiptId: receiptId,
      name: name ?? this.name,
      nameEn: nameEn ?? this.nameEn,
      price: price ?? this.price,
      category: category ?? this.category,
      subCategory: subCategory ?? this.subCategory,
      date: date ?? this.date,
      matchStep: matchStep ?? this.matchStep,
      confidence: confidence ?? this.confidence,
      isManual: isManual,
      isShare: isShare,
      isDuplicateSuspect: isDuplicateSuspect,
      isCorrected: isCorrected ?? this.isCorrected,
      suggestions: suggestions,
    );
  }
}
