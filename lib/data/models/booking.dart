/// A request to book places on a tour (trip). Mirrors `trip_bookings`.
///
/// Only the person who booked and the tour's owner/admins can read a
/// booking (enforced by RLS); contact details never reach other users.
library;

enum BookingStatus {
  pending('Pending'),
  confirmed('Confirmed'),
  rejected('Rejected'),
  cancelled('Cancelled');

  const BookingStatus(this.label);
  final String label;

  static BookingStatus parse(Object? v) => switch (v) {
    'confirmed' => confirmed,
    'rejected' => rejected,
    'cancelled' => cancelled,
    _ => pending,
  };

  /// Pending and confirmed bookings are "open": one per person per tour.
  bool get isOpen => this == pending || this == confirmed;
}

class TourBooking {
  const TourBooking({
    required this.id,
    required this.tripId,
    required this.userId,
    required this.fullName,
    required this.phone,
    required this.email,
    required this.participants,
    required this.preferredDate,
    required this.status,
    required this.createdAt,
    this.message = '',
    this.responseNote = '',
    this.reviewedAt,
  });

  final String id;
  final String tripId;
  final String userId;
  final String fullName;

  /// International form, e.g. +8801712345678.
  final String phone;
  final String email;
  final int participants;
  final DateTime preferredDate;
  final String message;
  final BookingStatus status;

  /// The organiser's reply when confirming, rejecting or cancelling.
  final String responseNote;
  final DateTime createdAt;
  final DateTime? reviewedAt;

  bool get isOpen => status.isOpen;

  TourBooking copyWith({
    BookingStatus? status,
    String? responseNote,
    DateTime? reviewedAt,
  }) => TourBooking(
    id: id,
    tripId: tripId,
    userId: userId,
    fullName: fullName,
    phone: phone,
    email: email,
    participants: participants,
    preferredDate: preferredDate,
    message: message,
    status: status ?? this.status,
    responseNote: responseNote ?? this.responseNote,
    createdAt: createdAt,
    reviewedAt: reviewedAt ?? this.reviewedAt,
  );
}

/// What the booking form sends. [clientToken] is created once per form so
/// a retried submission cannot create a second booking.
class BookingRequest {
  const BookingRequest({
    required this.tripId,
    required this.fullName,
    required this.phone,
    required this.email,
    required this.participants,
    required this.preferredDate,
    required this.clientToken,
    this.message = '',
  });

  final String tripId;
  final String fullName;
  final String phone;
  final String email;
  final int participants;
  final DateTime preferredDate;
  final String message;
  final String clientToken;
}

/// A person the owner selected to see a Custom tour. Mirrors
/// `trip_audience`. [userId] is null until that email has an account.
class AudienceEntry {
  const AudienceEntry({
    required this.id,
    required this.tripId,
    required this.email,
    required this.createdAt,
    this.userId,
  });

  final String id;
  final String tripId;
  final String email;
  final String? userId;
  final DateTime createdAt;
}
