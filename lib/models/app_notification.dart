enum NotificationKind { invite, cancelled }

/// One line in the notifications inbox: someone shared an outing with you,
/// or cancelled one you joined. Mirrors a row of the `notifications` table.
class AppNotification {
  AppNotification({
    required this.id,
    required this.userId,
    required this.outingId,
    required this.kind,
    required this.createdAt,
    this.readAt,
  });

  final String id;

  /// Who it is for.
  final String userId;
  final String outingId;
  final NotificationKind kind;
  final DateTime createdAt;
  DateTime? readAt;

  bool get unread => readAt == null;
}
