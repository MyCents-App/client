import 'expense_item.dart';

enum ReceiptStatus { processing, needsReview, confirmed }

/// Whether the user told us to expect one photo (short) or several photos of
/// the same physical receipt (long) during capture.
enum ReceiptMode { short, long }

class Receipt {
  Receipt({
    required this.id,
    required this.shopName,
    this.shopNameEn,
    required this.date,
    this.ocrEngine = 'Surya',
    required this.status,
    required this.subtotal,
    required this.tax,
    required this.total,
    required this.imageAssetPaths,
    this.mode = ReceiptMode.short,
    required this.items,
  });

  final String id;
  final String shopName;

  /// English rendering of [shopName] for display, when one is known. The
  /// receipt's own text stays in [shopName]; see [ExpenseItem.nameEn].
  final String? shopNameEn;
  final DateTime date;
  final String ocrEngine;
  ReceiptStatus status;
  final double subtotal;
  final double tax;
  final double total;

  /// One entry per photo captured for this receipt, in capture order. A
  /// [ReceiptMode.long] receipt may have 2-3 entries for one physical
  /// receipt that didn't fit in a single photo.
  final List<String> imageAssetPaths;
  final ReceiptMode mode;
  final List<ExpenseItem> items;
}

/// A single line the OCR/extraction step read off the receipt, before
/// categorization runs. Editable by the user on the extraction-confirm step.
class DraftItem {
  DraftItem({
    required this.id,
    required this.name,
    this.nameEn,
    this.quantity = 1,
    required this.price,
  });

  final String id;
  String name;

  /// On-device translation of [name] (ML Kit), filled in on the extraction
  /// review screen and editable there. Sent to the backend as `nameEn`,
  /// where the catalog's own English overrides it when the item is known.
  /// Null until translated, or when [name] has no Thai in it.
  String? nameEn;
  int quantity;
  double price;
}

/// The raw OCR/extraction result for a receipt (possibly spanning multiple
/// photos), shown to the user for confirmation before categorization runs.
class ExtractionDraft {
  ExtractionDraft({
    required this.sampleIds,
    required this.mode,
    required this.shopName,
    this.shopNameEn,
    required this.date,
    required this.items,
    required this.total,
    required this.imageAssetPaths,
    this.taxAmount,
    this.basketDiscount,
    this.reconciles = true,
    this.ocrTexts = const [],
  });

  /// Which canned demo receipt(s) this draft was built from. Not shown to
  /// the user — only used by [MockScan] to look up plausible categorization
  /// results once the user confirms the (possibly edited) extraction.
  final List<String> sampleIds;

  final ReceiptMode mode;
  String shopName;

  /// See [DraftItem.nameEn].
  String? shopNameEn;
  DateTime date;
  List<DraftItem> items;
  double total;
  final List<String> imageAssetPaths;

  /// VAT the engine lifted out of [items] because tax is not a purchase —
  /// categorizing it would corrupt every per-category spending total.
  /// Null when tax is already included in the item prices.
  double? taxAmount;

  /// A basket-wide discount as printed, before the engine spread it across
  /// item prices. Item prices already reflect it; this is for display.
  double? basketDiscount;

  /// False when the engine found that the numbers do not add up — item sum
  /// plus tax minus discount differs from the printed total by more than 3%.
  /// Usually a dropped or misread line, so the confirm screen should draw
  /// attention to the totals rather than hide it.
  final bool reconciles;

  /// Raw OCR text, one entry per captured page in capture order. Forwarded to
  /// the backend so a misread item can be traced to the page it came from
  /// without re-running OCR.
  final List<String> ocrTexts;
}
