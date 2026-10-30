import 'friend.dart';

/// An even slice of [price] among [ways] people, to the satang, rounded
/// half-up — the server's rule (`_even_share` in repositories/splits.py), so
/// a share worked out here matches one worked out there.
///
/// Needed client-side because the server's even split counts only the
/// people a share is SENT to. The payer is never sent, so "me and Alice,
/// blank amount" divided one way and handed Alice the whole item.
double evenShare(double price, int ways) =>
    ways <= 0 ? price : (price * 100 / ways).round() / 100;

/// One (item, person) pair to share. An item shared by N people is N of
/// these against the same [itemId] — the shape that makes "item 2, split
/// between A and B" expressible at all.
class ItemShare {
  const ItemShare({
    required this.itemId,
    this.assigneeEmail,
    this.shareAmount,
  });

  final String itemId;

  /// Email is the addressable identity — the only field that resolves a
  /// person. Display names are not unique and never resolve anybody.
  ///
  /// Null means the share belongs to NOBODY: the other party does not use
  /// MyCents, so there is no account to assign to and nobody to notify. The
  /// amount still comes off the payer, which is the whole point — otherwise
  /// they carry a cost they did not incur.
  final String? assigneeEmail;

  /// Null divides the item's price evenly among everyone assigned to it.
  final double? shareAmount;
}

enum SplitStatus { draft, pending, settled }

/// `pending` -> `accepted` [terminal]
/// `pending` -> `rejectedOnce` -> (original user reassigns) -> `pending` (new assignee)
///                              -> (original user insists)   -> `insisted`
/// `insisted` -> `accepted` [terminal]
/// `insisted` -> `rejectedTwice` [terminal, unresolved]
/// Local id standing in for "nobody" — a share whose assignee is null on the
/// wire because the other party has no MyCents account, or because the payer
/// discarded it. The server never sends this string; it exists so the app can
/// group and display such shares like any other member.
const nobodyMemberId = '__nobody__';

/// The pseudo-member standing for "nobody".
///
/// A share given to them is sent with no assigneeEmail, which the server
/// stores as an assignment belonging to nobody — already `discarded`, since
/// there is no account to notify and no answer to wait for. The amount still
/// comes off the payer, which is the entire reason the option exists: the
/// alternative was carrying a cost you did not incur, or deleting a line that
/// is partly yours.
final nobodyMember = Friend(
  id: nobodyMemberId,
  displayName: 'No one',
  email: '',
);

enum ResponseStatus {
  pending,
  accepted,
  rejectedOnce,
  insisted,
  rejectedTwice,

  /// Nobody's. The payer said this share was not their own consumption and
  /// no one accepted it, so it counts against neither side. Reached either by
  /// discarding after a rejection, or by assigning to "No one" because the
  /// other party has no MyCents account.
  discarded,
}

/// One member's share of one item within a split. A shared item is
/// represented as multiple [Assignment]s against the same [itemId].
class Assignment {
  Assignment({
    required this.id,
    required this.splitId,
    required this.itemId,
    required this.itemName,
    required this.merchantName,
    required this.memberId,
    required this.shareAmount,
    this.itemPrice,
    this.responseStatus = ResponseStatus.pending,
  });

  final String id;
  final String splitId;

  /// What the WHOLE item cost, when the server knows it. Lets a screen show
  /// the payer's own remainder (price minus every share) without refetching
  /// the receipt.
  final double? itemPrice;
  final String itemId;
  final String itemName;
  final String merchantName;
  String memberId;
  double shareAmount;
  ResponseStatus responseStatus;

  bool get isTerminal =>
      responseStatus == ResponseStatus.accepted || responseStatus == ResponseStatus.rejectedTwice;
}

class BillSplit {
  BillSplit({
    required this.id,
    required this.receiptId,
    required this.creatorId,
    required this.members,
    required this.itemAssignments,
    this.status = SplitStatus.draft,
  });

  final String id;
  final String receiptId;
  final String creatorId;
  final List<Friend> members;
  final List<Assignment> itemAssignments;
  SplitStatus status;

  double totalFor(String memberId) => itemAssignments
      .where((a) => a.memberId == memberId)
      .fold(0.0, (sum, a) => sum + a.shareAmount);

  List<Assignment> assignmentsFor(String memberId) =>
      itemAssignments.where((a) => a.memberId == memberId).toList();

  /// Every item in this split, in the order its first share was created.
  List<String> get itemIds {
    final seen = <String>[];
    for (final a in itemAssignments) {
      if (a.itemId.isNotEmpty && !seen.contains(a.itemId)) seen.add(a.itemId);
    }
    return seen;
  }

  List<Assignment> assignmentsForItem(String itemId) =>
      itemAssignments.where((a) => a.itemId == itemId).toList();

  /// What the payer keeps of one item: its price minus every share given out.
  ///
  /// Null when the server did not send the item's price, in which case the
  /// caller must not invent one — showing a wrong remainder is worse than
  /// showing none.
  double? payerRemainderForItem(String itemId) {
    final shares = assignmentsForItem(itemId);
    if (shares.isEmpty) return null;
    final price = shares.first.itemPrice;
    if (price == null) return null;
    final out = shares.fold(0.0, (sum, a) => sum + a.shareAmount);
    return price - out;
  }

  bool get allResponded =>
      itemAssignments.isNotEmpty && itemAssignments.every((a) => a.isTerminal);
}
