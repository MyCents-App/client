import '../../models/app_notification.dart';
import '../../models/app_user.dart';
import '../../models/bill_split.dart';
import '../../models/category.dart';
import '../../models/expense_item.dart';
import '../../models/friend.dart';
import '../../models/receipt.dart';

/// JSON <-> model translation for the REST backend.
///
/// The wire format is camelCase and matches the Dart field names closely, so
/// most of this is mechanical. The interesting cases are commented.
class Mappers {
  const Mappers._();

  // --- primitives ---------------------------------------------------------

  /// Money crosses the wire as a STRING (`"18.00"`), not a float.
  ///
  /// Postgres `numeric(12,2)` serializes that way, and it is deliberate on
  /// both sides: binary floats cannot represent 0.1 exactly, so a receipt's
  /// items stop summing to its total after enough additions. Parsed to double
  /// only here, at the display boundary.
  static double money(dynamic value) {
    if (value == null) return 0;
    if (value is num) return value.toDouble();
    return double.tryParse(value.toString()) ?? 0;
  }

  static double? moneyOrNull(dynamic value) =>
      value == null ? null : money(value);

  static DateTime date(dynamic value, {DateTime? fallback}) {
    if (value == null) return fallback ?? DateTime.now();
    return DateTime.tryParse(value.toString())?.toLocal() ??
        fallback ??
        DateTime.now();
  }

  // --- categories ---------------------------------------------------------

  /// The backend sends the category LABEL (`"Food & Dining"`), which matches
  /// `CategoryX.label` exactly — that is why migration 0002 renamed the
  /// Postgres enum value from 'Bills' to 'Bills & Utilities'. Keeping the two
  /// spellings identical is what removes the need for a mapping table here.
  static Category? categoryOrNull(dynamic label) {
    if (label == null) return null;
    final text = label.toString();
    for (final c in Category.values) {
      if (c.label == text) return c;
    }
    return null;
  }

  /// Placeholder for an item the pipeline could not resolve.
  ///
  /// The backend legitimately returns `category: null` (migration 0004: null
  /// means "awaiting user review"), but `ExpenseItem.category` is
  /// non-nullable. The app's own convention already covers this — the mock
  /// assigns a plausible category with `matchStep: 6` and the review screen
  /// keys off [ExpenseItem.needsInput], never the value itself.
  ///
  /// The value is therefore never shown as a decision, and it is never sent
  /// back as one: `RestApiRepository` only PATCHes categories the user
  /// actually picked, and the backend refuses to confirm a receipt while any
  /// item is still null. So a placeholder cannot leak into a confirmed
  /// expense.
  static const Category unresolvedCategory = Category.foodDining;

  // --- models -------------------------------------------------------------

  static AppUser user(Map<String, dynamic> json) => AppUser(
        uid: json['uid'] as String,
        email: json['email'] as String? ?? '',
        displayName: json['displayName'] as String? ?? '',
        avatarUrl: json['avatarUrl'] as String?,
        monthlyBudget: money(json['monthlyBudget']),
      );

  /// A blank English name is no English name.
  static String? _nonEmpty(Object? value) {
    final text = value?.toString().trim();
    return (text == null || text.isEmpty) ? null : text;
  }

  static ExpenseItem expenseItem(Map<String, dynamic> json) {
    final resolved = categoryOrNull(json['category']);
    final needsReview = resolved == null;
    return ExpenseItem(
      id: json['id'] as String,
      receiptId: json['receiptId'] as String?,
      name: json['name'] as String? ?? '',
      nameEn: _nonEmpty(json['nameEn']),
      price: money(json['price']),
      category: resolved ?? unresolvedCategory,
      subCategory: json['subcategory'] as String? ?? otherSubcategory,
      date: date(json['expenseDate'] ?? json['createdAt']),
      // Force the review path when the server has no category, whatever the
      // step says — needsInput is derived from these two fields.
      matchStep: needsReview ? 6 : (json['pipelineStep'] as int? ?? 6),
      confidence: needsReview ? 0 : money(json['pipelineConfidence']),
      isManual: json['isManual'] as bool? ?? false,
      isShare: json['isShare'] == true,
      isDuplicateSuspect: json['isDuplicateSuspect'] == true,
      isCorrected: json['isUserCorrected'] as bool? ?? false,
    );
  }

  /// The review screen's one-tap choices: the item's own category first, then
  /// the backend's `categoryAlternatives`. Empty unless there is at least one
  /// real alternative — an item awaiting review gets the full picker instead.
  /// A label this app does not know is skipped rather than guessed at, and
  /// a subcategory not offered under its category becomes "Other".
  static List<CategoryOption> suggestions(
      Category? resolved, String subCategory, dynamic alternatives) {
    if (resolved == null || alternatives is! List) return const [];
    final out = [CategoryOption(resolved, subCategory)];
    for (final raw in alternatives) {
      if (raw is! Map) continue;
      final category = categoryOrNull(raw['category']);
      if (category == null || out.any((o) => o.category == category)) continue;
      final sub = raw['subcategory'] as String?;
      out.add(CategoryOption(
          category,
          sub != null && category.subcategories.contains(sub)
              ? sub
              : otherSubcategory));
    }
    return out.length > 1 ? out : const [];
  }

  /// Items on the review screen, straight from `/receipts/categorize`.
  static ExpenseItem reviewItem(Map<String, dynamic> json, DateTime when) {
    final resolved = categoryOrNull(json['category']);
    final needsReview = json['needsReview'] as bool? ?? (resolved == null);
    final subCategory = json['subcategory'] as String? ?? otherSubcategory;
    return ExpenseItem(
      id: json['id'] as String,
      name: json['name'] as String? ?? '',
      nameEn: _nonEmpty(json['nameEn']),
      price: money(json['price']),
      category: resolved ?? unresolvedCategory,
      subCategory: subCategory,
      date: when,
      matchStep: needsReview ? 6 : (json['pipelineStep'] as int? ?? 6),
      confidence: needsReview ? 0 : money(json['pipelineConfidence']),
      isCorrected: json['isUserCorrected'] as bool? ?? false,
      suggestions: needsReview
          ? const []
          : suggestions(resolved, subCategory, json['categoryAlternatives']),
    );
  }

  static Receipt receipt(
    Map<String, dynamic> json, {
    List<ExpenseItem>? items,
    List<String> imagePaths = const [],
  }) {
    final resolvedItems = items ??
        ((json['items'] as List?)
                ?.map((e) => reviewItem(
                    Map<String, dynamic>.from(e as Map),
                    date(json['receiptDate'] ?? json['createdAt'])))
                .toList() ??
            const <ExpenseItem>[]);

    final total = money(json['totalAmount']);
    final tax = money(json['taxAmount']);
    // The app's Receipt has no discount field, and subtotal is not stored
    // server-side — it is derivable, so derive it rather than adding a column.
    final itemsTotal =
        resolvedItems.fold<double>(0, (sum, item) => sum + item.price);

    return Receipt(
      id: json['id'] as String,
      shopName: json['shopName'] as String? ?? 'Unknown',
      shopNameEn: _nonEmpty(json['shopNameEn']),
      date: date(json['receiptDate'] ?? json['createdAt']),
      ocrEngine: 'Surya',
      status: receiptStatus(json['status'] as String?),
      subtotal: itemsTotal,
      tax: tax,
      total: total == 0 ? itemsTotal + tax : total,
      imageAssetPaths: imagePaths,
      mode: (json['mode'] as String?) == 'long'
          ? ReceiptMode.long
          : ReceiptMode.short,
      items: resolvedItems,
    );
  }

  static ReceiptStatus receiptStatus(String? status) {
    switch (status) {
      case 'confirmed':
        return ReceiptStatus.confirmed;
      case 'categorization_review':
      case 'extraction_review':
        return ReceiptStatus.needsReview;
      default:
        return ReceiptStatus.processing;
    }
  }

  static Friend friend(Map<String, dynamic> json) {
    // /friends returns BOTH ids: `id` is the friendship row, `userId` is the
    // person. /users/search returns only the person. Friend.id must be the
    // user id (that is what an assignment points at), so the friendship id
    // rides along separately for removal.
    final userId = json['userId'] as String?;
    return Friend(
      id: userId ?? json['id'] as String,
      displayName: json['displayName'] as String? ??
          (json['email'] as String? ?? '').split('@').first,
      email: json['email'] as String? ?? '',
      friendshipId: userId == null ? null : json['id'] as String?,
    );
  }

  static ResponseStatus responseStatus(String? value) {
    switch (value) {
      case 'accepted':
        return ResponseStatus.accepted;
      case 'rejectedOnce':
        return ResponseStatus.rejectedOnce;
      case 'insisted':
        return ResponseStatus.insisted;
      case 'rejectedTwice':
        return ResponseStatus.rejectedTwice;
      case 'discarded':
        return ResponseStatus.discarded;
      default:
        return ResponseStatus.pending;
    }
  }

  static Assignment assignment(Map<String, dynamic> json, {String splitId = ''}) =>
      Assignment(
        id: json['id'] as String,
        splitId: json['splitId'] as String? ?? splitId,
        itemId: json['itemId'] as String? ?? '',
        // Denormalized server-side (db_plan.md §3.5) precisely so a
        // notification or a shared-item row renders without another fetch.
        itemName: json['itemName'] as String? ?? '',
        merchantName: json['merchantName'] as String? ?? '',
        memberId: json['assigneeUserId'] as String? ?? nobodyMemberId,
        shareAmount: money(json['shareAmount']),
        itemPrice: json['itemPrice'] == null ? null : money(json['itemPrice']),
        responseStatus: responseStatus(json['responseStatus'] as String?),
      );

  static BillSplit split(Map<String, dynamic> json) {
    final rawAssignments = (json['assignments'] as List? ?? const [])
        .map((e) => Map<String, dynamic>.from(e as Map))
        .toList();
    final splitId = json['id'] as String;

    // The split view carries one row per (item, assignee); members are the
    // distinct assignees. Built from the assignments rather than fetched
    // separately so the two can never disagree about who is in the split.
    final seen = <String, Friend>{};
    for (final a in rawAssignments) {
      final id = a['assigneeUserId'] as String? ?? '';
      // A null assignee is a share that belongs to nobody (0007). It still
      // needs a row in the summary — otherwise the amount silently vanishes
      // from the breakdown and the item's shares stop adding up to its price.
      if (id.isEmpty) {
        seen.putIfAbsent(
          nobodyMemberId,
          () => Friend(
            id: nobodyMemberId,
            displayName: 'No one',
            email: 'not a MyCents user',
          ),
        );
        continue;
      }
      if (seen.containsKey(id)) continue;
      seen[id] = Friend(
        id: id,
        displayName: a['assigneeName'] as String? ??
            (a['assigneeEmail'] as String? ?? '').split('@').first,
        email: a['assigneeEmail'] as String? ?? '',
      );
    }

    return BillSplit(
      id: splitId,
      receiptId: json['receiptId'] as String? ?? '',
      creatorId: json['createdBy'] as String? ?? '',
      members: seen.values.toList(),
      itemAssignments:
          rawAssignments.map((a) => assignment(a, splitId: splitId)).toList(),
      status: splitStatus(json['status'] as String?),
    );
  }

  static AppNotification notification(Map<String, dynamic> json) {
    final type = notificationType(json['type'] as String?);
    return AppNotification(
      id: json['id'] as String,
      type: type,
      // The server stores structured facts, not prose, so the sentence is
      // composed here — it keeps wording a client concern and lets it be
      // translated without a migration.
      text: notificationText(type, json),
      refId: json['relatedReceiptId'] as String?,
      assignmentId: json['relatedAssignmentId'] as String?,
      merchantName: json['merchantName'] as String?,
      itemSummary: json['itemSummary'] as String?,
      amount: moneyOrNull(json['amount']),
      fromName: json['actorName'] as String?,
      createdAt: date(json['createdAt']),
      isRead: json['isRead'] as bool? ?? false,
    );
  }

  static String notificationText(NotificationType type, Map<String, dynamic> j) {
    final who = j['actorName'] as String? ?? 'Someone';
    final shop = j['merchantName'] as String?;
    final at = shop == null ? '' : ' from $shop';
    switch (type) {
      case NotificationType.splitCreated:
        // itemSummary names every item shared with you in that split
        // ("Coke, Chips and Ice"). A manual expense has no shop and the
        // server files its name as the merchant; "Dinner from Dinner" reads
        // badly, so the shop is dropped when it only repeats the item.
        final items = j['itemSummary'] as String?;
        final where = items != null && items == shop ? '' : at;
        return '$who shared ${items ?? 'an item'} with you$where.';
      case NotificationType.splitAccepted:
        return '$who accepted the item you shared$at.';
      case NotificationType.splitRejected:
      case NotificationType.splitRejectedOnce:
        return "$who didn't accept the item you shared$at.";
      case NotificationType.splitInsisted:
        return '$who thinks this is correct — please take another look.';
      case NotificationType.splitUnresolved:
        return "$who declined again$at. This item stays with you.";
      case NotificationType.splitSettled:
        return 'Everyone has responded to your split$at.';
      case NotificationType.friendRequest:
        return '$who added you as a friend.';
    }
  }

  static SplitStatus splitStatus(String? value) {
    switch (value) {
      case 'settled':
        return SplitStatus.settled;
      case 'pending':
        return SplitStatus.pending;
      default:
        return SplitStatus.draft;
    }
  }

  static NotificationType notificationType(String? value) {
    switch (value) {
      case 'splitCreated':
        return NotificationType.splitCreated;
      case 'splitAccepted':
        return NotificationType.splitAccepted;
      case 'splitRejected':
      case 'splitRejectedOnce':
        return NotificationType.splitRejectedOnce;
      case 'splitInsisted':
        return NotificationType.splitInsisted;
      case 'splitUnresolved':
        return NotificationType.splitUnresolved;
      case 'splitSettled':
        return NotificationType.splitSettled;
      default:
        return NotificationType.friendRequest;
    }
  }
}
