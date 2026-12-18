// Guest browsing (signed out) in demo mode.
//
// Covers the guest regression list: open without login, browse Home and
// every Public tour, open tour details, search and filter, no access to
// Private/Custom tours, sign-in required to book, and the return to the
// same tour's booking form after login or sign-up.
//
// Demo data: t2 "Sajek Valley Cloud Trek" is Public; t1 is Private; t3 and
// t11 are Custom.

import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:tripmate/app/routes.dart';
import 'package:tripmate/data/models/trip.dart';
import 'package:tripmate/data/repositories/repositories.dart';
import 'package:tripmate/data/repositories/selectors.dart';
import 'package:tripmate/features/auth/auth_controller.dart';
import 'package:tripmate/features/auth/profile_setup_screen.dart';
import 'package:tripmate/features/auth/sign_in_screen.dart';
import 'package:tripmate/features/auth/sign_up_screen.dart';
import 'package:tripmate/features/auth/verify_email_screen.dart';
import 'package:tripmate/features/bookings/book_tour_screen.dart';
import 'package:tripmate/features/destinations/widgets/destination_hero_carousel.dart';
import 'package:tripmate/features/explore/explore_trip_screen.dart';
import 'package:tripmate/features/explore_bd/explore_bd_routes.dart';
import 'package:tripmate/features/home/home_screen.dart';

import 'interactions_test.dart' show Harness, start, finish;

Finder key(String k) => find.byKey(Key(k));

const _bookingReason = 'Please log in or create an account to book this tour.';

/// Public tours a guest should find in Explore.
List<Trip> listedTours(Harness h) => h
    .read(tripsProvider)
    .where(
      (t) =>
          t.visibility == TripVisibility.public &&
          !t.isArchived &&
          !t.isCancelled &&
          (t.status == TripStatus.upcoming || t.status == TripStatus.ongoing),
    )
    .toList();

void main() {
  testWidgets('1–2. a visitor opens TripMate and browses Home', (tester) async {
    final h = await start(tester, signedIn: false);
    expect(h.read(authProvider).isSignedIn, isFalse);
    expect(find.byType(HomeScreen), findsOneWidget);
    expect(find.byType(SignInScreen), findsNothing);
    expect(key('guest-header'), findsOneWidget);
    expect(key('guest-login'), findsWidgets);
    expect(key('guest-signup'), findsWidgets);
    // The banner and Explore Bangladesh are unchanged.
    expect(find.byType(DestinationHeroCarousel), findsOneWidget);
    await h.reveal(key('explore-bd-home'));
    expect(key('explore-bd-home'), findsOneWidget);
    await h.reveal(key('home-guest-tours'));
    expect(key('home-guest-tours'), findsOneWidget);
    // No personal data for guests.
    expect(find.byTooltip('Notifications'), findsNothing);
    expect(h.read(myTripsProvider), isEmpty);
    expect(h.read(myBookingsProvider), isEmpty);
    expect(h.read(unreadNotificationCountProvider), 0);
    await finish(h);
  });

  testWidgets('3. every Public tour is listed, nothing else', (tester) async {
    final h = await start(tester, signedIn: false);
    await h.go(AppRoutes.explore);
    final expected = listedTours(h);
    expect(expected, isNotEmpty);
    expect(
      h.read(exploreTripsProvider).map((t) => t.id).toSet(),
      expected.map((t) => t.id).toSet(),
    );
    for (final t in expected) {
      await h.expectShown(t.title);
    }
    for (final hidden in [
      "Cox's Bazar Beach Escape", // t1 Private
      'Sundarbans Mangrove Safari', // t3 Custom
      'Tanguar Haor Houseboat', // t11 Custom
    ]) {
      expect(find.text(hidden), findsNothing, reason: hidden);
    }
    await finish(h);
  });

  testWidgets('4. a visitor opens a Public tour’s full details', (
    tester,
  ) async {
    final h = await start(tester, signedIn: false);
    await h.push(AppRoutes.exploreTrip('t2'));
    expect(find.byType(ExploreTripScreen), findsOneWidget);
    expect(find.text('Sajek Valley Cloud Trek'), findsWidgets);
    expect(key('visibility-public'), findsWidgets);
    await h.expectShown('About this trip');
    await h.expectShown('Itinerary preview');
    expect(key('guest-booking-hint'), findsOneWidget);
    expect(key('book-tour-button'), findsOneWidget);
    // Only the organiser is shown, never the member list.
    final owner = h.read(userByIdProvider('u2'))!;
    final member = h.read(userByIdProvider('u3'))!; // a t2 member
    await h.expectShown(owner.name);
    expect(find.text(member.name.split(' ').first), findsNothing);
    await finish(h);
  });

  testWidgets('5. a visitor searches and filters Public tours', (tester) async {
    final h = await start(tester, signedIn: false);
    await h.go(AppRoutes.explore);
    await tester.enterText(
      find.widgetWithText(TextField, 'Search destinations or trips'),
      'Sajek',
    );
    await h.settle(400);
    expect(find.text('1 trip found'), findsOneWidget);
    expect(find.text('Sajek Valley Cloud Trek'), findsWidgets);
    expect(find.text('Old Dhaka Heritage Walk'), findsNothing);

    // A category chip filters too.
    await tester.enterText(
      find.widgetWithText(TextField, 'Search destinations or trips'),
      '',
    );
    await h.settle(300);
    final t2 = h.read(tripByIdProvider('t2'))!;
    await h.tap(find.widgetWithText(ChoiceChip, t2.category.label));
    await h.settle(400);
    for (final t in listedTours(h)) {
      final shown = find.text(t.title).evaluate().isNotEmpty;
      if (t.category != t2.category) {
        expect(shown, isFalse, reason: t.title);
      }
    }
    expect(find.text(t2.title), findsWidgets);
    await finish(h);
  });

  testWidgets('6. Private and Custom tours are not reachable by link', (
    tester,
  ) async {
    final h = await start(tester, signedIn: false);
    for (final id in ['t1', 't3', 't11']) {
      expect(h.read(canViewTripProvider(id)), isFalse, reason: id);
      await h.go(AppRoutes.exploreTrip(id));
      expect(find.text('Trip not found'), findsOneWidget, reason: id);
      expect(find.byType(ExploreTripScreen), findsOneWidget);
      expect(key('book-tour-button'), findsNothing, reason: id);
    }
    // Their booking forms are behind sign-in, and after it still hidden.
    await h.go(AppRoutes.bookTour('t1'));
    expect(find.byType(SignInScreen), findsOneWidget);
    await finish(h);
  });

  testWidgets('7–8. Book tour asks a guest to log in; nothing is booked', (
    tester,
  ) async {
    final h = await start(tester, signedIn: false);
    final before = h.read(bookingsProvider).length;
    await h.push(AppRoutes.exploreTrip('t2'));
    await h.tap(key('book-tour-button'));
    await h.settle();
    expect(find.byType(SignInScreen), findsOneWidget);
    expect(find.byType(BookTourScreen), findsNothing);
    expect(key('sign-in-reason'), findsOneWidget);
    expect(find.text(_bookingReason), findsOneWidget);
    expect(h.read(bookingsProvider).length, before);
    // A direct link to the form is guarded the same way.
    await h.go(AppRoutes.bookTour('t2'));
    expect(find.byType(SignInScreen), findsOneWidget);
    expect(find.text(_bookingReason), findsOneWidget);
    await finish(h);
  });

  testWidgets('9. after login the guest is back on that tour’s booking form', (
    tester,
  ) async {
    final h = await start(tester, signedIn: false);
    await h.push(AppRoutes.exploreTrip('t9'));
    await h.tap(key('book-tour-button'));
    await h.settle();
    expect(find.byType(SignInScreen), findsOneWidget);

    await h.type('Email', 'ayaan@tripmate.dev');
    await h.type('Password', 'TripMate2026');
    await h.tapText('Sign in');
    await h.settle();

    expect(h.read(authProvider).isSignedIn, isTrue);
    expect(find.byType(BookTourScreen), findsOneWidget);
    final t9 = h.read(tripByIdProvider('t9'))!;
    expect(find.text(t9.title), findsWidgets);
    expect(key('booking-submit'), findsOneWidget);
    // Back leads to the tour, not to search.
    await h.tester.pageBack();
    await h.settle(800);
    expect(find.byType(ExploreTripScreen), findsOneWidget);
    expect(find.text(t9.title), findsWidgets);
    await finish(h);
  });

  testWidgets('9b. sign-up also returns to the booking form', (tester) async {
    final h = await start(tester, signedIn: false);
    await h.push(AppRoutes.exploreTrip('t9'));
    await h.tap(key('book-tour-button'));
    await h.settle();
    await h.tapText('Sign up');
    await h.settle();
    expect(find.byType(SignUpScreen), findsOneWidget);
    expect(find.text(_bookingReason), findsOneWidget);
    await h.type('Full name', 'Nadia Rahman');
    await h.type('Email', 'nadia@tripmate.dev');
    await h.type('Password', 'TripMate2026');
    await h.type('Confirm password', 'TripMate2026');
    await h.tap(find.byType(Checkbox));
    await h.tapText('Create account');
    // Demo mode skips the email code (no email is sent).
    await h.settle(3000);
    expect(find.byType(VerifyEmailScreen), findsNothing);
    expect(find.byType(ProfileSetupScreen), findsOneWidget);
    final skip = find.widgetWithText(TextButton, 'Skip for now');
    await h.settle(6000); // let the confirmation snackbar go
    await h.reveal(skip);
    await tester.tap(skip);
    await h.settle();
    expect(find.byType(BookTourScreen), findsOneWidget);
    expect(find.text(h.read(tripByIdProvider('t9'))!.title), findsWidgets);
    await finish(h);
  });

  testWidgets('account actions ask for sign-in, browsing does not', (
    tester,
  ) async {
    final h = await start(tester, signedIn: false);

    // Account tabs show a friendly panel instead of bouncing.
    for (final tab in [
      AppRoutes.trips,
      AppRoutes.expenses,
      AppRoutes.profile,
    ]) {
      await h.go(tab);
      expect(key('guest-gate'), findsOneWidget, reason: tab);
      expect(find.byType(SignInScreen), findsNothing, reason: tab);
    }

    // Request to join a tour.
    await h.go(AppRoutes.explore);
    await h.push(AppRoutes.exploreTrip('t2'));
    await h.tap(key('request-join-button'));
    await h.settle();
    expect(find.byType(SignInScreen), findsOneWidget);
    expect(
      find.text('Please log in or create an account to join this tour.'),
      findsOneWidget,
    );
    await h.tap(key('continue-as-guest'));
    await h.settle();
    expect(find.byType(ExploreTripScreen), findsOneWidget);

    // Creating a trip.
    await h.go(AppRoutes.createTrip);
    expect(find.byType(SignInScreen), findsOneWidget);
    await finish(h);
  });

  testWidgets('Explore Bangladesh is open to guests; favourites need login', (
    tester,
  ) async {
    final h = await start(tester, signedIn: false);
    await h.push(ExploreBdRoutes.destination('coxs-bazar'));
    expect(key('explore-destination-name'), findsOneWidget);
    expect(key('explore-language-selector'), findsOneWidget);
    await h.tap(key('explore-lang-bn'));
    await h.settle(500);
    expect(
      tester.widget<Text>(key('explore-destination-name')).data,
      'কক্সবাজার',
    );
    // Saving a favourite belongs to an account.
    await h.tap(key('explore-save-coxs-bazar').first);
    await h.settle();
    expect(find.byType(SignInScreen), findsOneWidget);
    expect(
      find.text('Please log in or create an account to save favourites.'),
      findsOneWidget,
    );
    await finish(h);
  });

  testWidgets('10. signing out returns to guest browsing, data hidden', (
    tester,
  ) async {
    final h = await start(tester);
    expect(h.read(myTripsProvider), isNotEmpty);
    // Not awaited: the demo delay runs on the test clock in settle().
    final out = h.read(authProvider.notifier).signOut();
    await h.settle();
    await out;
    await h.go(AppRoutes.home);
    expect(key('guest-header'), findsOneWidget);
    expect(h.read(myTripsProvider), isEmpty);
    expect(h.read(myBookingsProvider), isEmpty);
    expect(h.read(canViewTripProvider('t1')), isFalse);
    await finish(h);
  });
}
