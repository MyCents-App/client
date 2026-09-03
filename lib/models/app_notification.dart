enum NotificationType {
  splitCreated,
  splitAccepted,
  splitRejected,
  splitRejectedOnce,
  splitInsisted,
  splitSettled,
  splitUnresolved,
  friendRequest,
}

class AppNotification {
  AppNotification({
    required this.id,
    required this.type,
    required this.text,
    this.refId,
    this.assignmentId,
    this.merchantName,
    this.itemSummary,
    this.amount,
    this.fromName,
    required this.createdAt,
    this.isRead = false,
  });

  final String id;
  final NotificationType type;
  final String text;
  final String? refId;

  /// Set for the shared-expense notification types (splitCreated,
  /// splitRejectedOnce, splitInsisted, splitAccepted, splitUnresolved) so
  /// tapping the notification can open the assignment's detail view.
  final String? assignmentId;
  final String? merchantName;
  final String? itemSummary;
  final double? amount;
  final String? fromName;

  final DateTime createdAt;
  bool isRead;
}
