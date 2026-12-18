enum NotificationType {
  invitation('Invitations'),
  joinRequest('Join requests'),
  member('Members'),
  expense('Expenses'),
  itinerary('Itinerary'),
  settlement('Settlements'),

  /// Group chat messages (one grouped notification per trip while unread).
  message('Messages'),

  /// Automatic reminders 3, 2 and 1 day before a trip starts.
  reminder('Reminders'),
  system('TripMate');

  const NotificationType(this.label);
  final String label;
}

/// An in-app notification. Mirrors the planned `notifications` table.
class AppNotification {
  const AppNotification({
    required this.id,
    required this.type,
    required this.title,
    required this.body,
    required this.createdAt,
    this.tripId,
    this.actorId,
    this.isRead = false,
    this.kind,
  });

  final String id;
  final NotificationType type;
  final String title;
  final String body;
  final DateTime createdAt;
  final String? tripId;

  /// The user who caused the notification, if any.
  final String? actorId;
  final bool isRead;

  /// A finer kind from the notification's data, e.g. 'booking' or
  /// 'tour_shared', used to choose where tapping it leads.
  final String? kind;

  AppNotification copyWith({bool? isRead}) => AppNotification(
    id: id,
    type: type,
    title: title,
    body: body,
    createdAt: createdAt,
    tripId: tripId,
    actorId: actorId,
    isRead: isRead ?? this.isRead,
    kind: kind,
  );
}
