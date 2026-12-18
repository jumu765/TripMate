// Visibility and booking permissions, in demo mode.
//
// The demo backend applies the same rules as the database (RLS and the
// book_tour/review_booking functions, tested in
// supabase/tests/database/09_tour_visibility_bookings.test.sql). These tests
// switch between users of the demo data:
//   u1  Ayaan   owner of t1 (Private) and t3 (Custom, shared with u4)
//   u2  Nadia   owner of t2 (Public)
//   u4  Farhan  selected to see t3 ("user B" for Custom tours)
//   u6  Rafi    an ordinary member of t2 (not an admin)
//   u10 Zarif   unrelated to t1 and t3 ("user C")

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:tripmate/core/logic/booking_rules.dart';
import 'package:tripmate/core/services/preferences.dart';
import 'package:tripmate/data/backend/backend.dart';
import 'package:tripmate/data/models/booking.dart';
import 'package:tripmate/data/models/trip.dart';
import 'package:tripmate/data/repositories/repositories.dart';
import 'package:tripmate/data/repositories/selectors.dart';

class _Who extends Notifier<String> {
  @override
  String build() => 'u1';
  void set(String id) => state = id;
}

final _who = NotifierProvider<_Who, String>(_Who.new);

late ProviderContainer c;

void as(String userId) => c.read(_who.notifier).set(userId);
bool canView(String tripId) => c.read(canViewTripProvider(tripId));
List<String> explore() => [for (final t in c.read(exploreTripsProvider)) t.id];
TripMateBackend get backend => c.read(backendProvider);

BookingRequest request(
  String tripId, {
  String phone = '01712345678',
  String token = '11111111-1111-4111-8111-111111111111',
  String message = 'Two of us, vegetarian food please.',
}) {
  final trip = c.read(tripByIdProvider(tripId))!;
  return BookingRequest(
    tripId: tripId,
    fullName: 'Zarif Mahmud',
    phone: phone,
    email: 'zarif.mahmud@example.com',
    participants: 2,
    preferredDate: BookingRules.dateWindow(trip)!.first,
    message: message,
    clientToken: token,
  );
}

void main() {
  setUp(() async {
    SharedPreferences.setMockInitialValues({});
    final sp = await SharedPreferences.getInstance();
    c = ProviderContainer(
      overrides: [
        sharedPreferencesProvider.overrideWithValue(sp),
        currentUserIdProvider.overrideWith((ref) => ref.watch(_who)),
      ],
    );
  });
  tearDown(() => c.dispose());

  group('visibility', () {
    test('the demo data has one tour of each kind', () {
      Trip t(String id) => c.read(tripByIdProvider(id))!;
      expect(t('t1').visibility, TripVisibility.private);
      expect(t('t2').visibility, TripVisibility.public);
      expect(t('t3').visibility, TripVisibility.custom);
    });

    test('1. a Public tour is visible to an unrelated user', () {
      as('u10');
      expect(canView('t2'), isTrue);
      expect(explore(), contains('t2'));
    });

    test('2. a Private tour is hidden from non-members', () {
      as('u10');
      expect(canView('t1'), isFalse);
      expect(explore(), isNot(contains('t1')));
      // Members still see it.
      as('u4');
      expect(canView('t1'), isTrue);
    });

    test('3. a Custom tour is visible to the selected user only', () {
      as('u4');
      expect(canView('t3'), isTrue);
      expect([for (final t in c.read(sharedWithMeTripsProvider)) t.id], ['t3']);
      as('u10');
      expect(canView('t3'), isFalse);
      expect(c.read(sharedWithMeTripsProvider), isEmpty);
    });

    test('Private and Custom tours never appear in Explore or search', () {
      for (final u in ['u1', 'u4', 'u10']) {
        as(u);
        final ids = explore();
        for (final id in ids) {
          expect(
            c.read(tripByIdProvider(id))!.visibility,
            TripVisibility.public,
            reason: '$u sees $id',
          );
        }
        expect(ids, isNot(contains('t1')));
        expect(ids, isNot(contains('t3')));
      }
    });

    test('there is no limit on how many tours someone can create', () async {
      as('u10');
      for (var i = 0; i < 12; i++) {
        await backend.createTrip(
          title: 'Tour number $i',
          destination: 'Sylhet',
          description: '',
          startDate: DateTime.now().add(const Duration(days: 10)),
          endDate: DateTime.now().add(const Duration(days: 12)),
          budgetCents: 0,
          visibility: TripVisibility.values[i % 3],
          category: TripCategory.values.first,
          coverStyle: 0,
        );
      }
      final mine = c
          .read(tripsProvider)
          .where(
            (t) => t.ownerId == 'u10' && t.title.startsWith('Tour number'),
          );
      expect(mine.length, 12);
    });
  });

  group('custom audience', () {
    test('the owner adds a person, who can then see the tour', () async {
      as('u1');
      await backend.addAudience('t3', 'Zarif.Mahmud@example.com');
      expect(
        c.read(tripAudienceProvider('t3')).map((a) => a.email),
        contains('zarif.mahmud@example.com'),
      );
      as('u10');
      expect(canView('t3'), isTrue);
    });

    test('duplicates, bad emails and non-owners are refused', () async {
      as('u1');
      await expectLater(
        backend.addAudience('t3', 'farhan.ahmed@example.com'),
        throwsA(isA<BackendFailure>()),
      );
      await expectLater(
        backend.addAudience('t3', 'not-an-email'),
        throwsA(isA<BackendFailure>()),
      );
      as('u4');
      await expectLater(
        backend.addAudience('t3', 'zarif.mahmud@example.com'),
        throwsA(isA<BackendFailure>()),
      );
      // Only the demo's existing entry (u4) remains.
      expect(c.read(tripAudienceProvider('t3')).map((a) => a.userId), ['u4']);
    });

    test('removing a person hides the tour from them again', () async {
      as('u1');
      await backend.addAudience('t3', 'zarif.mahmud@example.com');
      final entry = c
          .read(tripAudienceProvider('t3'))
          .firstWhere((a) => a.userId == 'u10');
      await backend.removeAudience(entry);
      as('u10');
      expect(canView('t3'), isFalse);
    });

    test('an open booking keeps the tour visible to the traveller', () {
      // u4 is in t3's audience and has a pending booking on it (demo b1).
      as('u4');
      expect(c.read(myOpenBookingProvider('t3')), isNotNull);
      expect(canView('t3'), isTrue);
    });
  });

  group('bookings', () {
    test('4. a booking with a valid phone and message is saved', () async {
      as('u10');
      final b = await backend.submitBooking(request('t2'));
      expect(b.status, BookingStatus.pending);
      expect(b.phone, '+8801712345678');
      expect(b.message, 'Two of us, vegetarian food please.');
      expect(b.userId, 'u10');
      expect(c.read(myOpenBookingProvider('t2'))?.id, b.id);
      expect(c.read(myBookingsProvider).first.id, b.id);
    });

    test('a retried submission does not create a second booking', () async {
      as('u10');
      final first = await backend.submitBooking(request('t2'));
      final again = await backend.submitBooking(request('t2'));
      expect(again.id, first.id);
      expect(
        c
            .read(bookingsProvider)
            .where((b) => b.tripId == 't2' && b.userId == 'u10'),
        hasLength(1),
      );
      // A new form (new token) while a booking is open is refused.
      await expectLater(
        backend.submitBooking(
          request('t2', token: '22222222-2222-4222-8222-222222222222'),
        ),
        throwsA(isA<BackendFailure>()),
      );
    });

    test('invalid details are refused by the backend too', () async {
      as('u10');
      await expectLater(
        backend.submitBooking(request('t2', phone: '12345')),
        throwsA(isA<BackendFailure>()),
      );
      await expectLater(
        backend.submitBooking(request('t2', message: 'x' * 501)),
        throwsA(isA<BackendFailure>()),
      );
      expect(
        c.read(myBookingsProvider).where((b) => b.tripId == 't2'),
        isEmpty,
      );
    });

    test('hidden tours cannot be booked', () async {
      as('u10');
      for (final id in ['t1', 't3']) {
        await expectLater(
          backend.submitBooking(request(id)),
          throwsA(
            isA<BackendFailure>().having(
              (e) => e.message,
              'message',
              'Tour not found.',
            ),
          ),
        );
      }
    });

    test(
      '5. the creator sees the contact details and manages the booking',
      () async {
        as('u10');
        final b = await backend.submitBooking(request('t2'));
        as('u2'); // owner of t2
        final list = c.read(tripBookingsProvider('t2'));
        final mine = list.firstWhere((x) => x.id == b.id);
        expect(mine.phone, '+8801712345678');
        expect(
          c.read(pendingBookingsToReviewProvider),
          greaterThanOrEqualTo(1),
        );

        await backend.reviewBooking(
          mine,
          BookingStatus.confirmed,
          note: 'See you',
        );
        final confirmed = c
            .read(bookingsProvider)
            .firstWhere((x) => x.id == b.id);
        expect(confirmed.status, BookingStatus.confirmed);
        expect(confirmed.responseNote, 'See you');
        // Only allowed transitions.
        await expectLater(
          backend.reviewBooking(confirmed, BookingStatus.rejected),
          throwsA(isA<BackendFailure>()),
        );

        as('u10');
        expect(
          c.read(myBookingsProvider).first.status,
          BookingStatus.confirmed,
        );
        expect(c.read(myBookingsProvider).first.responseNote, 'See you');
      },
    );

    test(
      '6. unrelated users and plain members cannot see or manage it',
      () async {
        as('u10');
        final b = await backend.submitBooking(request('t2'));
        for (final u in ['u6', 'u4']) {
          // u6 is an ordinary member of t2; u4 is unrelated.
          as(u);
          expect(c.read(tripBookingsProvider('t2')), isEmpty, reason: u);
          expect(
            c.read(myBookingsProvider).where((x) => x.id == b.id),
            isEmpty,
          );
          await expectLater(
            backend.reviewBooking(b, BookingStatus.confirmed),
            throwsA(isA<BackendFailure>()),
          );
          await expectLater(
            backend.cancelBooking(b),
            throwsA(isA<BackendFailure>()),
          );
        }
        expect(
          c.read(bookingsProvider).firstWhere((x) => x.id == b.id).status,
          BookingStatus.pending,
        );
      },
    );

    test('the traveller cancels and may book again', () async {
      as('u10');
      final b = await backend.submitBooking(request('t2'));
      await backend.cancelBooking(b);
      expect(c.read(myOpenBookingProvider('t2')), isNull);
      final again = await backend.submitBooking(
        request('t2', token: '33333333-3333-4333-8333-333333333333'),
      );
      expect(again.status, BookingStatus.pending);
    });

    test('owners and members cannot book their own tour', () async {
      as('u2');
      await expectLater(
        backend.submitBooking(request('t2')),
        throwsA(isA<BackendFailure>()),
      );
      as('u6');
      await expectLater(
        backend.submitBooking(request('t2')),
        throwsA(isA<BackendFailure>()),
      );
    });
  });
}
