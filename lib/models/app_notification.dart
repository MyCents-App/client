enum NotificationType { splitCreated, splitAccepted, splitRejected, splitSettled, friendRequest }

class AppNotification {
  AppNotification({
    required this.id,
    required this.type,
    required this.text,
    this.refId,
    required this.createdAt,
    this.isRead = false,
  });

  final String id;
  final NotificationType type;
  final String text;
  final String? refId;
  final DateTime createdAt;
  bool isRead;
}
