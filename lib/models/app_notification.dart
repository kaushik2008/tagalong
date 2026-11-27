/// What a notification is about. The names in the database are
/// invite, cancelled, join_request, request_accepted and request_declined.
enum NotificationKind {
  /// Someone shared an outing with you.
  invite,

  /// An outing you joined (or asked to join) was cancelled.
  cancelled,

  /// Someone asked to join an outing you host. The inbox doesn't list these
  /// one by one: its "Waiting for your answer" section shows who is still
  /// waiting, straight from the outing. This is what the phone notification
  /// is made from.
  joinRequest,

  /// The host accepted your request to join.
  requestAccepted,

  /// The host declined your request to join.
  requestDeclined,
}

/// One notification. Mirrors a row of the `notifications` table.
class AppNotification {
  AppNotification({
    required this.id,
    required this.userId,
    required this.outingId,
    required this.kind,
    required this.createdAt,
    this.actorId,
    this.readAt,
  });

  final String id;

  /// Who it is for.
  final String userId;
  final String outingId;
  final NotificationKind kind;
  final DateTime createdAt;

  /// Who caused it: the person who asked to join, or the host who answered.
  /// Null for invitations and cancellations, where it is the outing's host.
  final String? actorId;
  DateTime? readAt;

  bool get unread => readAt == null;
}
