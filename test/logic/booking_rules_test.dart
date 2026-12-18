import 'dart:math';

import 'package:flutter_test/flutter_test.dart';
import 'package:tripmate/core/logic/booking_rules.dart';
import 'package:tripmate/data/models/booking.dart';
import 'package:tripmate/data/models/trip.dart';

Trip _trip({
  required DateTime start,
  required DateTime end,
  String owner = 'owner',
  bool cancelled = false,
}) => Trip(
  id: 't',
  title: 'Test tour',
  destination: 'Sylhet',
  description: '',
  startDate: start,
  endDate: end,
  budgetCents: 0,
  ownerId: owner,
  category: TripCategory.values.first,
  maxMembers: 10,
  visibility: TripVisibility.public,
  createdAt: DateTime(2026),
  isCancelled: cancelled,
);

TourBooking _booking(BookingStatus s) => TourBooking(
  id: 'b',
  tripId: 't',
  userId: 'me',
  fullName: 'A B',
  phone: '+8801712345678',
  email: 'a@b.co',
  participants: 1,
  preferredDate: DateTime(2027),
  status: s,
  createdAt: DateTime(2026),
);

void main() {
  group('phone numbers', () {
    test('Bangladeshi mobiles in every common form become +880…', () {
      for (final input in [
        '01712345678',
        '017 1234 5678',
        '0171-234-5678',
        '8801712345678',
        '+8801712345678',
        '+880 1712-345678',
      ]) {
        expect(
          BookingRules.normalizePhone(input),
          '+8801712345678',
          reason: input,
        );
        expect(BookingRules.phone(input), isNull, reason: input);
      }
    });

    test('international numbers need a leading +', () {
      expect(BookingRules.normalizePhone('+447911123456'), '+447911123456');
      expect(BookingRules.normalizePhone('447911123456'), isNull);
    });

    test('invalid numbers are rejected with a clear message', () {
      for (final input in [
        '',
        '12345',
        '0171234567', // one digit short
        '017123456789', // one digit long
        '01212345678', // not a mobile operator prefix
        '+88017123', // malformed +880
        'phone',
        '+0123456789',
      ]) {
        expect(BookingRules.phone(input), isNotNull, reason: input);
      }
    });
  });

  group('form fields', () {
    test('name', () {
      expect(BookingRules.name(''), isNotNull);
      expect(BookingRules.name('A'), isNotNull);
      expect(BookingRules.name('A' * 81), isNotNull);
      expect(BookingRules.name('Ayaan Rahman'), isNull);
    });

    test('email', () {
      expect(BookingRules.email(''), isNotNull);
      expect(BookingRules.email('not-an-email'), isNotNull);
      expect(BookingRules.email('a@b'), isNotNull);
      expect(BookingRules.email('ayaan@example.com'), isNull);
    });

    test('participants: 1 to 50', () {
      expect(BookingRules.participants(''), isNotNull);
      expect(BookingRules.participants('0'), isNotNull);
      expect(BookingRules.participants('51'), isNotNull);
      expect(BookingRules.participants('abc'), isNotNull);
      expect(BookingRules.participants('1'), isNull);
      expect(BookingRules.participants('50'), isNull);
    });

    test('message is optional and at most 500 characters', () {
      expect(BookingRules.message(null), isNull);
      expect(BookingRules.message(''), isNull);
      expect(BookingRules.message('x' * 500), isNull);
      expect(BookingRules.message('x' * 501), isNotNull);
    });
  });

  group('preferred date', () {
    final today = DateTime(2027, 3, 10);

    test('must fall within the tour, from today onwards', () {
      final trip = _trip(
        start: DateTime(2027, 3, 8),
        end: DateTime(2027, 3, 14),
      );
      final w = BookingRules.dateWindow(trip, today: today)!;
      expect(w.first, DateTime(2027, 3, 10));
      expect(w.last, DateTime(2027, 3, 14));
      expect(BookingRules.date(null, trip, today: today), isNotNull);
      expect(
        BookingRules.date(DateTime(2027, 3, 9), trip, today: today),
        isNotNull,
      );
      expect(
        BookingRules.date(DateTime(2027, 3, 15), trip, today: today),
        isNotNull,
      );
      expect(
        BookingRules.date(DateTime(2027, 3, 10), trip, today: today),
        isNull,
      );
      expect(
        BookingRules.date(DateTime(2027, 3, 14, 18), trip, today: today),
        isNull,
      );
    });

    test('a future tour starts at its first day; an ended tour has none', () {
      final future = _trip(
        start: DateTime(2027, 4, 1),
        end: DateTime(2027, 4, 3),
      );
      expect(
        BookingRules.dateWindow(future, today: today)!.first,
        DateTime(2027, 4, 1),
      );
      final ended = _trip(
        start: DateTime(2027, 3, 1),
        end: DateTime(2027, 3, 9),
      );
      expect(BookingRules.dateWindow(ended, today: today), isNull);
    });
  });

  group('eligibility', () {
    final today = DateTime(2027, 1, 1);
    final trip = _trip(start: DateTime(2027, 2, 1), end: DateTime(2027, 2, 3));

    BookingEligibility check({
      Trip? t,
      String user = 'me',
      bool member = false,
      TourBooking? open,
    }) => bookingEligibility(
      trip: t ?? trip,
      userId: user,
      isActiveMember: member,
      openBooking: open,
      today: today,
    );

    test('allowed for an outsider with no open booking', () {
      expect(check(), BookingEligibility.allowed);
    });
    test('owner, member, open booking, cancelled and ended are refused', () {
      expect(check(user: 'owner'), BookingEligibility.ownTour);
      expect(check(member: true), BookingEligibility.alreadyMember);
      expect(
        check(open: _booking(BookingStatus.pending)),
        BookingEligibility.alreadyBooked,
      );
      expect(
        check(
          t: _trip(start: trip.startDate, end: trip.endDate, cancelled: true),
        ),
        BookingEligibility.closed,
      );
      expect(
        check(
          t: _trip(start: DateTime(2026, 12, 1), end: DateTime(2026, 12, 2)),
        ),
        BookingEligibility.ended,
      );
    });
    test('pending and confirmed are open; rejected and cancelled are not', () {
      expect(BookingStatus.pending.isOpen, isTrue);
      expect(BookingStatus.confirmed.isOpen, isTrue);
      expect(BookingStatus.rejected.isOpen, isFalse);
      expect(BookingStatus.cancelled.isOpen, isFalse);
      expect(BookingStatus.parse('confirmed'), BookingStatus.confirmed);
      expect(BookingStatus.parse('unknown'), BookingStatus.pending);
    });
  });

  test('client tokens are distinct version-4 UUIDs', () {
    final uuid = RegExp(
      r'^[0-9a-f]{8}-[0-9a-f]{4}-4[0-9a-f]{3}-[89ab][0-9a-f]{3}-[0-9a-f]{12}$',
    );
    final tokens = {for (var i = 0; i < 200; i++) newClientToken()};
    expect(tokens.length, 200);
    expect(tokens.every(uuid.hasMatch), isTrue);
    expect(newClientToken(Random(1)), newClientToken(Random(1)));
  });
}
