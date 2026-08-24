import 'friend.dart';

enum SplitStatus { draft, pending, settled }

enum ResponseStatus { pending, accepted, rejected }

/// One member's share of one item within a split. A shared item is
/// represented as multiple [Assignment]s against the same [itemId].
class Assignment {
  Assignment({
    required this.itemId,
    required this.memberId,
    required this.shareAmount,
    this.responseStatus = ResponseStatus.pending,
  });

  final String itemId;
  final String memberId;
  final double shareAmount;
  ResponseStatus responseStatus;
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

  bool get allResponded => itemAssignments.isNotEmpty &&
      itemAssignments.every((a) => a.responseStatus != ResponseStatus.pending);
}
