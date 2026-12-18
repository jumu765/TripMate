/// One message in a trip's private group chat (`public.trip_messages`).
///
/// Only active members of the trip (the owner included) can read or send
/// them; the database enforces this, including for live (Realtime) updates.
class ChatMessage {
  const ChatMessage({
    required this.id,
    required this.tripId,
    required this.senderId,
    required this.body,
    required this.createdAt,
  });

  final String id;
  final String tripId;

  /// Null when the sender's account was deleted.
  final String? senderId;
  final String body;
  final DateTime createdAt;
}
