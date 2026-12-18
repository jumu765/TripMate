import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:tripmate/app/routes.dart';
import 'package:tripmate/core/theme/app_theme.dart';
import 'package:tripmate/data/featured_destinations.dart';
import 'package:tripmate/data/models/destination.dart';
import 'package:tripmate/data/models/trip.dart';
import 'package:tripmate/features/destinations/destination_details_screen.dart';
import 'package:tripmate/features/destinations/widgets/destination_hero_carousel.dart';
import 'package:tripmate/features/home/home_screen.dart';
import 'package:tripmate/features/trips/trip_form_screen.dart';

import 'interactions_test.dart' show start, finish;

const _interval = Duration(milliseconds: 4500);
const _slide = Duration(milliseconds: 700);

/// Pumps a lone carousel on a phone-sized screen.
Future<List<FeaturedDestination>> pumpCarousel(
  WidgetTester tester, {
  bool dark = false,
  Size size = const Size(1080, 2340),
  double ratio = 2.75,
  List<FeaturedDestination> destinations = featuredDestinations,
}) async {
  tester.view.physicalSize = size;
  tester.view.devicePixelRatio = ratio;
  addTearDown(tester.view.reset);
  final explored = <FeaturedDestination>[];
  await tester.pumpWidget(
    MaterialApp(
      theme: AppTheme.light(useGoogleFonts: false),
      darkTheme: AppTheme.dark(useGoogleFonts: false),
      themeMode: dark ? ThemeMode.dark : ThemeMode.light,
      home: Scaffold(
        body: Center(
          child: DestinationHeroCarousel(
            destinations: destinations,
            onExplore: explored.add,
          ),
        ),
      ),
    ),
  );
  await tester.pump();
  return explored;
}

String counter(WidgetTester tester) => tester
    .widget<Text>(find.byKey(const Key('carousel-counter')))
    .textSpan!
    .toPlainText();

DestinationHeroCarouselState state(WidgetTester tester) =>
    tester.state(find.byType(DestinationHeroCarousel));

Future<void> waitSlide(WidgetTester tester) async {
  await tester.pump(); // first frame: the slide animation starts here
  await tester.pump(_slide);
  await tester.pump(const Duration(milliseconds: 50));
}

/// Unmounts so the carousel cancels its timer (the test fails on a
/// pending timer, which also proves disposal works).
Future<void> unmount(WidgetTester tester) async {
  await tester.pumpWidget(const SizedBox());
  await tester.pump(const Duration(seconds: 1));
}

void main() {
  group('content', () {
    test('six destinations in the required order', () {
      expect(featuredDestinations.map((d) => d.name), [
        "Cox's Bazar",
        'Sylhet',
        'Sadapathor',
        'Bandarban',
        'Kanchanjungha View',
        'Sajek Valley',
      ]);
      expect(featuredDestinations[2].location, contains('Bholaganj'));
      expect(featuredDestinations[4].location, contains('Tetulia'));
    });

    test('every destination has a bundled photo, credit and details', () {
      final ids = <String>{};
      for (final d in featuredDestinations) {
        expect(ids.add(d.id), isTrue, reason: 'unique id ${d.id}');
        final file = File(d.imageAsset);
        expect(file.existsSync(), isTrue, reason: d.imageAsset);
        expect(file.lengthSync(), lessThan(400 * 1024), reason: d.imageAsset);
        expect(d.credit.author, isNotEmpty);
        expect(d.credit.license, matches(RegExp(r'^CC')));
        expect(
          d.credit.sourceUrl,
          startsWith('https://commons.wikimedia.org/wiki/File:'),
        );
        expect(d.description.length, greaterThan(80));
        expect(d.highlights, isNotEmpty);
        expect(d.searchTerms, isNotEmpty);
      }
    });

    test('trips are matched by destination text, not invented', () {
      final coxs = featuredDestinationById('coxs-bazar')!;
      final sajek = featuredDestinationById('sajek')!;
      Trip trip(String dest) => Trip(
        id: dest,
        title: 'Trip',
        destination: dest,
        description: '',
        startDate: DateTime(2027),
        endDate: DateTime(2027, 1, 3),
        budgetCents: 0,
        visibility: TripVisibility.public,
        category: TripCategory.beach,
        ownerId: 'u1',
        createdAt: DateTime(2026),
      );
      expect(coxs.matchesTrip(trip("Cox's Bazar, Chattogram")), isTrue);
      expect(coxs.matchesTrip(trip('Inani Beach')), isTrue);
      expect(coxs.matchesTrip(trip('Sylhet')), isFalse);
      expect(sajek.matchesTrip(trip('SAJEK valley')), isTrue);
      expect(featuredDestinationById('nowhere'), isNull);
    });
  });

  group('carousel', () {
    testWidgets('starts on the first destination with all the parts', (
      tester,
    ) async {
      await pumpCarousel(tester);
      expect(counter(tester), '01 / 06');
      expect(find.text("Cox's Bazar"), findsOneWidget);
      expect(find.text('FEATURED DESTINATION'), findsOneWidget);
      expect(find.text('Explore Destination'), findsOneWidget);
      for (var i = 0; i < 6; i++) {
        expect(find.byKey(Key('carousel-dot-$i')), findsOneWidget);
      }
      expect(find.byKey(const Key('carousel-previous')), findsOneWidget);
      expect(find.byKey(const Key('carousel-next')), findsOneWidget);
      expect(tester.takeException(), isNull);
      await unmount(tester);
    });

    testWidgets('slides automatically every 4.5 s and loops forever', (
      tester,
    ) async {
      await pumpCarousel(tester);
      expect(state(tester).isAutoPlaying, isTrue);
      await tester.pump(const Duration(milliseconds: 4000));
      expect(counter(tester), '01 / 06'); // not yet
      await tester.pump(const Duration(milliseconds: 500)); // 4.5 s tick
      for (var i = 2; i <= 6; i++) {
        await waitSlide(tester);
        expect(counter(tester), '0$i / 06');
        // The next tick is a full interval after the previous one.
        await tester.pump(
          _interval - _slide - const Duration(milliseconds: 50),
        );
      }
      // After the last one it wraps to the first, moving forward.
      await waitSlide(tester);
      expect(counter(tester), '01 / 06');
      expect(find.text("Cox's Bazar"), findsOneWidget);
      await unmount(tester);
    });

    testWidgets('swiping moves either way, including back past the first', (
      tester,
    ) async {
      await pumpCarousel(tester);
      final pager = find.byKey(const Key('destination-carousel'));
      await tester.drag(pager, const Offset(-200, 0));
      await tester.pumpAndSettle();
      expect(counter(tester), '02 / 06');
      await tester.drag(pager, const Offset(200, 0));
      await tester.pumpAndSettle();
      expect(counter(tester), '01 / 06');
      await tester.drag(pager, const Offset(200, 0));
      await tester.pumpAndSettle();
      expect(counter(tester), '06 / 06'); // infinite backwards
      expect(find.text('Sajek Valley'), findsOneWidget);
      await unmount(tester);
    });

    testWidgets('touching pauses auto-sliding; it resumes afterwards', (
      tester,
    ) async {
      await pumpCarousel(tester);
      final pager = find.byKey(const Key('destination-carousel'));
      final gesture = await tester.startGesture(tester.getCenter(pager));
      await tester.pump();
      expect(state(tester).isAutoPlaying, isFalse);
      await tester.pump(const Duration(seconds: 10)); // held: no sliding
      expect(counter(tester), '01 / 06');
      await gesture.up();
      await tester.pump();
      expect(state(tester).isAutoPlaying, isTrue);
      await tester.pump(_interval);
      await waitSlide(tester);
      expect(counter(tester), '02 / 06');
      await unmount(tester);
    });

    testWidgets('dots jump straight to a destination', (tester) async {
      await pumpCarousel(tester);
      await tester.tap(find.byKey(const Key('carousel-dot-4')));
      await waitSlide(tester);
      expect(counter(tester), '05 / 06');
      expect(find.text('Kanchanjungha View'), findsOneWidget);
      await tester.tap(find.byKey(const Key('carousel-dot-0')));
      await waitSlide(tester);
      expect(counter(tester), '01 / 06');
      await unmount(tester);
    });

    testWidgets('arrows go next and previous, wrapping at both ends', (
      tester,
    ) async {
      await pumpCarousel(tester);
      await tester.tap(find.byKey(const Key('carousel-previous')));
      await waitSlide(tester);
      expect(counter(tester), '06 / 06');
      await tester.tap(find.byKey(const Key('carousel-next')));
      await waitSlide(tester);
      expect(counter(tester), '01 / 06');
      await tester.tap(find.byKey(const Key('carousel-next')));
      await waitSlide(tester);
      expect(counter(tester), '02 / 06');
      await unmount(tester);
    });

    testWidgets('a manual move restarts the countdown', (tester) async {
      await pumpCarousel(tester);
      await tester.pump(const Duration(milliseconds: 4000));
      await tester.tap(find.byKey(const Key('carousel-next')));
      await waitSlide(tester);
      expect(counter(tester), '02 / 06');
      // The old 4.5 s deadline passes without an extra jump.
      await tester.pump(const Duration(milliseconds: 1000));
      expect(counter(tester), '02 / 06');
      await tester.pump(_interval);
      await waitSlide(tester);
      expect(counter(tester), '03 / 06');
      await unmount(tester);
    });

    testWidgets('Explore Destination reports the shown destination', (
      tester,
    ) async {
      final explored = await pumpCarousel(tester);
      await tester.tap(find.byKey(const Key('carousel-next')));
      await waitSlide(tester);
      await tester.tap(find.text('Explore Destination'));
      await tester.pump();
      expect(explored.single.id, 'sylhet');
      await unmount(tester);
    });

    testWidgets('a missing photo shows the fallback, not an error', (
      tester,
    ) async {
      final broken = FeaturedDestination(
        id: 'x',
        name: 'Broken',
        location: 'Nowhere',
        tagline: 'No photo',
        description: 'd',
        highlights: const ['h'],
        bestTime: 'b',
        gettingThere: 'g',
        travelTip: 't',
        imageAsset: 'assets/destinations/missing.jpg',
        placeholderColor: const Color(0xFF333333),
        credit: featuredDestinations.first.credit,
        category: TripCategory.beach,
        tripDestination: 'x',
        searchTerms: const ['x'],
      );
      await pumpCarousel(
        tester,
        destinations: [broken, featuredDestinations.first],
      );
      await tester.runAsync(() => Future<void>.delayed(Duration.zero));
      await tester.pump();
      expect(
        find.byKey(const Key('destination-image-fallback')),
        findsOneWidget,
      );
      expect(tester.takeException(), isNull);
      await unmount(tester);
    });

    for (final dark in [false, true]) {
      for (final size in [
        const Size(720, 1280), // small phone
        const Size(1080, 2340), // typical phone
        const Size(1600, 2560), // tablet
      ]) {
        testWidgets('${dark ? 'dark' : 'light'} ${size.width.toInt()}x'
            '${size.height.toInt()} lays out without overflow', (tester) async {
          await pumpCarousel(tester, dark: dark, size: size, ratio: 2);
          for (var i = 0; i < 6; i++) {
            await tester.tap(find.byKey(const Key('carousel-next')));
            await waitSlide(tester);
            expect(tester.takeException(), isNull, reason: 'slide $i');
          }
          await unmount(tester);
        });
      }
    }
  });

  group('on the Home dashboard', () {
    testWidgets('is the first section, under the top bar', (tester) async {
      // A tall screen builds the whole dashboard, so the order of every
      // section can be checked without scrolling.
      final h = await start(tester, size: const Size(1080, 9000));
      expect(find.byType(HomeScreen), findsOneWidget);
      final carousel = tester.getRect(find.byType(DestinationHeroCarousel));
      final topBar = tester.getRect(find.byKey(const Key('home-brand-header')));
      final explore = tester.getRect(find.byKey(const Key('explore-bd-home')));
      final search = tester.getRect(find.text('Search destinations or trips'));
      expect(carousel.top, greaterThan(topBar.bottom));
      // Explore Bangladesh is a separate section directly below the banner.
      expect(explore.top, greaterThanOrEqualTo(carousel.bottom));
      expect(search.top, greaterThan(explore.bottom));
      await finish(h);
    });

    testWidgets('Explore opens the destination; Plan pre-fills a new trip', (
      tester,
    ) async {
      final h = await start(tester);
      await tester.tap(find.byKey(const Key('explore-coxs-bazar')));
      await h.settle();
      expect(find.byType(DestinationDetailsScreen), findsOneWidget);
      expect(find.text('Best time to visit'), findsOneWidget);
      expect(find.textContaining('TripMate travel guide'), findsOneWidget);

      // Real data: the demo user's Cox's Bazar trip is listed.
      await h.reveal(find.textContaining('Trips to'));
      expect(find.byKey(const Key('no-destination-trips')), findsNothing);

      await h.tap(find.byKey(const Key('plan-trip-to-destination')));
      await h.settle();
      expect(find.byType(TripFormScreen), findsOneWidget);
      expect(find.text("Cox's Bazar, Chattogram"), findsOneWidget);
      await finish(h);
    });

    testWidgets('a destination without trips says so honestly', (tester) async {
      final h = await start(tester);
      await h.go(AppRoutes.destination('tetulia'));
      expect(find.text('Kanchanjungha View'), findsWidgets);
      await h.reveal(find.byKey(const Key('no-destination-trips')));
      expect(find.byKey(const Key('no-destination-trips')), findsOneWidget);
      await finish(h);
    });

    testWidgets('an unknown destination shows not found', (tester) async {
      final h = await start(tester);
      await h.go(AppRoutes.destination('atlantis'));
      expect(find.text('Destination not found'), findsWidgets);
      await finish(h);
    });

    testWidgets('detail pages open in dark mode on a small phone', (
      tester,
    ) async {
      final h = await start(
        tester,
        dark: true,
        size: const Size(720, 1280),
        ratio: 2,
      );
      for (final d in featuredDestinations) {
        await h.go(AppRoutes.destination(d.id));
        expect(tester.takeException(), isNull, reason: d.id);
      }
      await finish(h);
    });
  });
}
