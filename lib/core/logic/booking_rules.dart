// Booking rules shared by the booking form and the demo backend.
//
// The database function book_tour() applies the same rules again; these
// exist so the form can explain problems before anything is sent.

import 'dart:math';

import '../../data/models/booking.dart';
import '../../data/models/trip.dart';
import '../../data/models/trip_member.dart';
import '../utils/formatters.dart';

abstract final class BookingRules {
  static const maxParticipants = 50;
  static const maxMessage = 500;
  static const maxNote = 280;

  static final _bdLocal = RegExp(r'^01[3-9][0-9]{8}$');
  static final _bdNoPlus = RegExp(r'^8801[3-9][0-9]{8}$');
  static final _bdPlus = RegExp(r'^\+8801[3-9][0-9]{8}$');
  static final _intl = RegExp(r'^\+[1-9][0-9]{7,14}$');
  static final _separators = RegExp(r'[\s().-]');
  static final _email = RegExp(r'^[^@\s]+@[^@\s]+\.[^@\s]+$');

  /// The phone number in international form (+8801712345678), or null when
  /// it is not valid. Accepts Bangladeshi mobile numbers with or without
  /// the country code, and other countries' numbers written with "+".
  static String? normalizePhone(String input) {
    final v = input.replaceAll(_separators, '');
    if (_bdLocal.hasMatch(v)) return '+88$v';
    if (_bdNoPlus.hasMatch(v)) return '+$v';
    if (_bdPlus.hasMatch(v)) return v;
    if (v.startsWith('+880')) return null;
    if (_intl.hasMatch(v)) return v;
    return null;
  }

  static String? name(String? value) {
    final v = value?.trim() ?? '';
    if (v.isEmpty) return 'Enter your name';
    if (v.length < 2 || v.length > 80) return 'Use 2 to 80 characters';
    return null;
  }

  static String? phone(String? value) {
    final v = value?.trim() ?? '';
    if (v.isEmpty) return 'Enter a contact phone number';
    if (normalizePhone(v) == null) {
      return 'Enter a valid number, e.g. 01712345678 or +8801712345678';
    }
    return null;
  }

  static String? email(String? value) {
    final v = value?.trim() ?? '';
    if (v.isEmpty) return 'Enter your email address';
    if (v.length > 254 || !_email.hasMatch(v)) {
      return 'Enter a valid email address';
    }
    return null;
  }

  static String? participants(String? value) {
    final n = int.tryParse(value?.trim() ?? '');
    if (n == null) return 'Enter the number of people';
    if (n < 1 || n > maxParticipants) {
      return 'Between 1 and $maxParticipants people';
    }
    return null;
  }

  static String? message(String? value) =>
      (value?.trim().length ?? 0) > maxMessage
      ? 'At most $maxMessage characters'
      : null;

  /// Dates a booking can ask for: from the later of the tour start and
  /// [today] to the tour end. Null when the tour has already ended.
  static ({DateTime first, DateTime last})? dateWindow(
    Trip trip, {
    DateTime? today,
  }) {
    final t = Dates.dateOnly(today ?? Dates.today());
    final start = Dates.dateOnly(trip.startDate);
    final end = Dates.dateOnly(trip.endDate);
    if (end.isBefore(t)) return null;
    return (first: start.isBefore(t) ? t : start, last: end);
  }

  static String? date(DateTime? value, Trip trip, {DateTime? today}) {
    if (value == null) return 'Choose a date';
    final w = dateWindow(trip, today: today);
    final d = Dates.dateOnly(value);
    if (w == null || d.isBefore(w.first) || d.isAfter(w.last)) {
      return 'Choose a date within the tour dates';
    }
    return null;
  }
}

/// Why the current user can or cannot book a tour.
enum BookingEligibility {
  allowed,
  ownTour,
  alreadyMember,
  alreadyBooked,
  closed,
  ended;

  String get message => switch (this) {
    allowed => '',
    ownTour => 'This is your tour. Manage its bookings from the trip.',
    alreadyMember => 'You are already part of this tour.',
    alreadyBooked => 'You already have a booking for this tour.',
    closed => 'This tour is not taking bookings.',
    ended => 'This tour has ended.',
  };
}

BookingEligibility bookingEligibility({
  required Trip trip,
  required String userId,
  required bool isActiveMember,
  required TourBooking? openBooking,
  DateTime? today,
}) {
  if (trip.ownerId == userId) return BookingEligibility.ownTour;
  if (isActiveMember) return BookingEligibility.alreadyMember;
  if (trip.isCancelled || trip.isArchived) return BookingEligibility.closed;
  if (BookingRules.dateWindow(trip, today: today) == null) {
    return BookingEligibility.ended;
  }
  if (openBooking != null) return BookingEligibility.alreadyBooked;
  return BookingEligibility.allowed;
}

/// Places taken on a trip, counted as the database does (migration 020):
/// one per active member, plus the extra participants of each confirmed
/// booking whose booker is an active member.
int seatsTaken({
  required String tripId,
  required Iterable<TripMember> members,
  required Iterable<TourBooking> bookings,
}) {
  final active = {
    for (final m in members)
      if (m.tripId == tripId && m.isActive) m.userId,
  };
  var extra = 0;
  for (final b in bookings) {
    if (b.tripId == tripId &&
        b.status == BookingStatus.confirmed &&
        active.contains(b.userId)) {
      extra += b.participants - 1;
    }
  }
  return active.length + extra;
}

/// Why [participants] more places cannot be taken, or null when they fit.
String? placesProblem({
  required int maxMembers,
  required int taken,
  required int participants,
}) {
  final left = maxMembers - taken;
  if (participants <= left) return null;
  if (left <= 0) return 'This tour is full';
  return 'Only $left ${left == 1 ? 'place' : 'places'} left on this tour';
}

/// A random version-4 UUID used as a booking's idempotency key.
String newClientToken([Random? random]) {
  final r = random ?? Random.secure();
  final b = List<int>.generate(16, (_) => r.nextInt(256));
  b[6] = (b[6] & 0x0f) | 0x40;
  b[8] = (b[8] & 0x3f) | 0x80;
  String hex(int from, int to) =>
      [for (var i = from; i < to; i++) b[i].toRadixString(16).padLeft(2, '0')]
          .join();
  return '${hex(0, 4)}-${hex(4, 6)}-${hex(6, 8)}-${hex(8, 10)}-${hex(10, 16)}';
}
