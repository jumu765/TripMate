import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:tripmate/app/router.dart';
import 'package:tripmate/core/services/preferences.dart';
import 'package:tripmate/core/theme/app_theme.dart';
import 'package:tripmate/data/backend/backend_failure.dart';
import 'package:tripmate/data/repositories/repositories.dart';
import 'package:tripmate/features/destinations/widgets/destination_hero_carousel.dart';
import 'package:tripmate/features/explore_bd/data/explore_models.dart';
import 'package:tripmate/features/explore_bd/data/explore_providers.dart';
import 'package:tripmate/features/explore_bd/data/explore_repository.dart';
import 'package:tripmate/features/explore_bd/explore_bd_routes.dart';
import 'package:tripmate/features/explore_bd/screens/explore_attraction_screen.dart';
import 'package:tripmate/features/explore_bd/screens/explore_bd_screen.dart';
import 'package:tripmate/features/explore_bd/screens/explore_destination_screen.dart';
import 'package:tripmate/features/explore_bd/widgets/explore_home_section.dart';
import 'package:tripmate/features/explore_bd/widgets/explore_photo.dart';
import 'package:tripmate/features/home/home_screen.dart';
import 'package:tripmate/features/trips/trip_form_screen.dart';

import 'destination_carousel_test.dart' show counter;
import 'interactions_test.dart' show Harness, start, finish;

/// Explore Bangladesh widget tests, in demo mode (bundled content).
void main() {
  Finder key(String k) => find.byKey(Key(k));

  Future<void> search(Harness h, String text) async {
    await h.tester.enterText(key('explore-bd-search'), text);
    await h.settle(300);
  }

  group('on the Home dashboard', () {
    testWidgets('is a separate section below the banner', (tester) async {
      final h = await start(tester);
      expect(find.byType(HomeScreen), findsOneWidget);
      expect(find.byType(DestinationHeroCarousel), findsOneWidget);
      await h.reveal(key('explore-bd-home'));
      expect(find.byType(ExploreBangladeshHomeSection), findsOneWidget);
      expect(find.text('Explore Bangladesh'), findsOneWidget);
      expect(key('explore-bd-home-categories'), findsOneWidget);
      expect(key('explore-bd-home-cards'), findsOneWidget);
      // The section does not reuse or wrap the banner.
      expect(
        find.descendant(
          of: find.byType(ExploreBangladeshHomeSection),
          matching: find.byType(DestinationHeroCarousel),
        ),
        findsNothing,
      );
      await finish(h);
    });

    testWidgets('the banner still auto-slides with the section present', (
      tester,
    ) async {
      final h = await start(tester);
      expect(key('explore-bd-home'), findsOneWidget);
      final before = counter(tester);
      await h.settle(5300); // one 4.5 s interval plus the slide
      expect(counter(tester), isNot(before));
      final banner = tester.state<DestinationHeroCarouselState>(
        find.byType(DestinationHeroCarousel),
      );
      expect(banner.isAutoPlaying, isTrue);
      await finish(h);
    });

    testWidgets('View All Destinations opens the gallery', (tester) async {
      final h = await start(tester);
      await h.reveal(key('explore-bd-view-all'));
      expect(find.textContaining('View All Destinations ('), findsOneWidget);
      await h.tap(key('explore-bd-view-all'));
      await h.settle();
      expect(find.byType(ExploreBangladeshScreen), findsOneWidget);
      expect(key('explore-bd-featured'), findsOneWidget);
      expect(key('explore-bd-popular'), findsOneWidget);
      await finish(h);
    });

    testWidgets('a category shortcut opens the gallery filtered', (
      tester,
    ) async {
      final h = await start(tester);
      await h.reveal(key('explore-bd-home-categories'));
      await h.tap(key('explore-category-beaches').first);
      await h.settle();
      expect(find.byType(ExploreBangladeshScreen), findsOneWidget);
      expect(key('explore-bd-featured'), findsNothing, reason: 'filtering');
      await h.reveal(key('explore-card-coxs-bazar'));
      expect(key('explore-card-jaflong'), findsNothing);
      await finish(h);
    });
  });

  group('gallery', () {
    testWidgets('searches by name, district and attraction', (tester) async {
      final h = await start(tester);
      await h.push(ExploreBdRoutes.gallery());
      await search(h, 'Tanguar');
      expect(find.text('1 destination'), findsOneWidget);
      expect(key('explore-card-tanguar-haor'), findsOneWidget);

      await search(h, 'laboni'); // an attraction of Cox's Bazar
      expect(key('explore-card-coxs-bazar'), findsOneWidget);

      await search(h, 'zzzz');
      expect(key('explore-bd-empty'), findsOneWidget);
      expect(find.text('No matching destinations'), findsOneWidget);
      await h.tapText('Clear filters');
      expect(key('explore-bd-featured'), findsOneWidget);
      await finish(h);
    });

    testWidgets('filters by division and switches grid and list', (
      tester,
    ) async {
      final h = await start(tester);
      await h.push(ExploreBdRoutes.gallery(division: 'Khulna'));
      expect(find.text('4 destinations'), findsOneWidget);
      expect(key('explore-bd-grid'), findsOneWidget);
      await h.reveal(key('explore-card-sundarbans'));
      expect(key('explore-card-jaflong'), findsNothing);

      await h.tap(key('explore-bd-layout'));
      await h.settle(300);
      expect(key('explore-bd-list'), findsOneWidget);
      expect(key('explore-bd-grid'), findsNothing);
      await h.reveal(key('explore-tile-sundarbans'));

      await h.tap(key('explore-bd-division-Barishal'));
      await h.settle(300);
      await h.reveal(key('explore-tile-kuakata'));
      expect(key('explore-tile-sundarbans'), findsNothing);
      await finish(h);
    });

    testWidgets('favourites are saved, filtered and kept on the device', (
      tester,
    ) async {
      final h = await start(tester);
      await h.push(ExploreBdRoutes.gallery());
      await h.reveal(key('explore-save-jaflong'));
      await h.tap(key('explore-save-jaflong').first);
      await h.settle(300);
      expect(
        h.read(sharedPreferencesProvider).getStringList('explore_bd_saved_u1'),
        ['jaflong'],
      );
      await h.reveal(key('explore-bd-saved-filter'));
      expect(find.text('Favourites (1)'), findsOneWidget);

      // Let the reveal scroll come to rest, or the tap only stops it.
      await h.settle(800);
      await tester.tap(key('explore-bd-saved-filter'));
      await h.settle(300);
      expect(find.text('1 destination'), findsOneWidget);
      expect(key('explore-card-jaflong'), findsOneWidget);

      // Remove it again: the favourites list empties.
      await h.tap(key('explore-save-jaflong').first);
      await h.settle(300);
      expect(find.text('No favourites yet'), findsOneWidget);
      await finish(h);
    });

    testWidgets('opening a destination adds it to recently viewed', (
      tester,
    ) async {
      final h = await start(tester);
      await h.push(ExploreBdRoutes.gallery());
      expect(key('explore-bd-recent'), findsNothing);
      await h.push(ExploreBdRoutes.destination('kuakata'));
      expect(find.byType(ExploreDestinationScreen), findsOneWidget);
      h.read(routerProvider).pop();
      await h.settle();
      expect(key('explore-bd-recent'), findsOneWidget);
      expect(
        h.read(sharedPreferencesProvider).getStringList('explore_bd_recent_u1'),
        ['kuakata'],
      );
      await finish(h);
    });
  });

  group('destination details', () {
    testWidgets('show every section of the guide', (tester) async {
      final h = await start(tester);
      await h.push(ExploreBdRoutes.destination('coxs-bazar'));
      expect(find.text("Cox's Bazar"), findsWidgets);
      expect(
        tester.widget<Text>(key('explore-destination-location')).data,
        "Cox's Bazar · Chattogram Division",
      );
      expect(key('explore-photo-counter'), findsOneWidget);
      for (final section in [
        'introduction',
        'famous',
        'best-time',
        'activities',
        'attractions',
        'transport',
        'stay',
        'food',
        'budget',
        'safety',
        'map',
        'sources',
      ]) {
        await h.reveal(key('explore-section-$section'));
        expect(
          key('explore-section-$section'),
          findsOneWidget,
          reason: section,
        );
        // Each section says how far it can be trusted.
        if (section == 'introduction') {
          expect(find.textContaining('From Wikipedia'), findsWidgets);
        }
        if (section == 'famous') {
          expect(
            find.textContaining('Unverified general guidance'),
            findsWidgets,
          );
        }
      }
      expect(key('explore-coordinates'), findsOneWidget);
      await finish(h);
    });

    testWidgets('historical places include sourced history', (tester) async {
      final h = await start(tester);
      await h.push(ExploreBdRoutes.destination('lalbagh-fort'));
      await h.reveal(key('explore-section-history'));
      expect(key('explore-section-history'), findsOneWidget);
      await finish(h);
    });

    testWidgets('a place without coordinates says so', (tester) async {
      final h = await start(tester);
      await h.push(ExploreBdRoutes.destination('sajek-valley'));
      await h.reveal(key('explore-no-coordinates'));
      expect(key('explore-open-maps'), findsNothing);
      await finish(h);
    });

    testWidgets('Plan a trip opens the trip form pre-filled', (tester) async {
      final h = await start(tester);
      await h.push(ExploreBdRoutes.destination('jaflong'));
      await h.tap(key('explore-plan-trip'));
      await h.settle();
      expect(find.byType(TripFormScreen), findsOneWidget);
      expect(find.text('Jaflong, Sylhet'), findsOneWidget);
      await finish(h);
    });

    testWidgets('unknown destinations and attractions show not found', (
      tester,
    ) async {
      final h = await start(tester);
      await h.go(ExploreBdRoutes.destination('atlantis'));
      expect(find.text('Destination not found'), findsWidgets);
      await h.go(ExploreBdRoutes.attraction('coxs-bazar', 'nowhere'));
      expect(find.text('Attraction not found'), findsWidgets);
      await finish(h);
    });
  });

  group('attractions and itinerary', () {
    testWidgets('an attraction page shows distance only when known', (
      tester,
    ) async {
      final h = await start(tester);
      await h.push(ExploreBdRoutes.attraction('coxs-bazar', 'ramu'));
      expect(find.byType(ExploreAttractionScreen), findsOneWidget);
      expect(
        tester.widget<Text>(key('explore-attraction-distance')).data,
        matches(RegExp(r"^From Cox's Bazar: ≈ \d+ km straight-line\.$")),
      );
      await h.go(ExploreBdRoutes.attraction('coxs-bazar', 'laboni-beach'));
      expect(
        tester.widget<Text>(key('explore-attraction-distance')).data,
        "Distance from Cox's Bazar: not available.",
      );
      await finish(h);
    });

    testWidgets('adds an attraction to a trip itinerary', (tester) async {
      final h = await start(tester);
      final before = h.read(itineraryProvider).length;
      await h.push(ExploreBdRoutes.attraction('coxs-bazar', 'himchari'));
      await h.tap(key('explore-attraction-add'));
      await h.settle(600);
      expect(key('explore-itinerary-sheet'), findsOneWidget);
      final himchari = tester.widget<CheckboxListTile>(
        key('explore-stop-himchari'),
      );
      expect(himchari.value, isTrue, reason: 'preselected');
      await h.tap(key('explore-itinerary-add'));
      await h.settle();
      final items = h.read(itineraryProvider);
      expect(items.length, before + 1);
      final added = items.firstWhere((i) => i.title == 'Himchari');
      expect(added.location, "Himchari, Cox's Bazar");
      expect(added.notes, contains('Explore Bangladesh'));
      expect(find.textContaining('on this device'), findsOneWidget);
      await finish(h);
    });

    testWidgets('adds several selected attractions at once', (tester) async {
      final h = await start(tester);
      final before = h.read(itineraryProvider).length;
      await h.push(ExploreBdRoutes.destination('coxs-bazar'));
      await h.tap(key('explore-action-itinerary'));
      await h.settle(600);
      await h.tap(key('explore-stop-laboni-beach'));
      await h.reveal(key('explore-stop-marine-drive'));
      await h.tap(key('explore-stop-marine-drive'));
      await h.reveal(key('explore-itinerary-add'));
      expect(find.text('Add 2 stops'), findsOneWidget);
      await h.tap(key('explore-itinerary-add'));
      await h.settle();
      final items = h.read(itineraryProvider);
      expect(items.length, before + 2);
      final laboni = items.firstWhere((i) => i.title == 'Laboni Beach');
      final drive = items.firstWhere((i) => i.title == 'Marine Drive');
      expect(
        drive.startsAt.difference(laboni.startsAt),
        const Duration(hours: 1),
      );
      await finish(h);
    });
  });

  group('sharing and budget', () {
    testWidgets('shares a destination with a trip', (tester) async {
      final h = await start(tester);
      await h.push(ExploreBdRoutes.destination('sylhet'));
      await h.tap(key('explore-share'));
      await h.settle(600);
      expect(key('explore-share-sheet'), findsOneWidget);
      await h.tester.enterText(key('explore-share-note'), 'Day trip?');
      await h.tap(key('explore-share-send'));
      await h.settle();
      expect(find.textContaining('on this device'), findsOneWidget);
      await h.reveal(key('explore-section-shares'));
      expect(find.textContaining('“Day trip?”'), findsOneWidget);
      await finish(h);
    });

    testWidgets('the budget estimator totals entered prices', (tester) async {
      final h = await start(tester);
      await h.push(ExploreBdRoutes.budget('kuakata'));
      expect(
        find.textContaining('TripMate does not suggest prices'),
        findsOneWidget,
      );
      Future<void> enter(String k, String v) async {
        await h.reveal(key(k));
        await tester.enterText(key(k), v);
        await tester.pump();
      }

      await enter('budget-travellers', '4');
      await enter('budget-nights', '2');
      await enter('budget-stay', '6000');
      await enter('budget-food', '800');
      await enter('budget-transport', '1500');
      await enter('budget-activities', '500');
      await enter('budget-other', '1000');
      await h.reveal(key('budget-total'));
      // (12,000 + 9,600 + 6,000 + 2,000 + 1,000) × 1.10 = 33,660
      expect(tester.widget<Text>(key('budget-total')).data, '৳33,660');
      expect(tester.widget<Text>(key('budget-per-person')).data, '৳8,415');

      await h.reveal(key('budget-create-trip'));
      await h.tap(key('budget-create-trip'));
      await h.settle();
      expect(find.byType(TripFormScreen), findsOneWidget);
      expect(find.text('Kuakata, Patuakhali'), findsOneWidget);
      await h.reveal(find.text('33660'));
      expect(find.text('33660'), findsOneWidget);
      await finish(h);
    });
  });

  group('layout', () {
    for (final dark in [false, true]) {
      for (final size in [const Size(720, 1280), const Size(1600, 2560)]) {
        testWidgets(
          '${dark ? 'dark' : 'light'} ${size.width.toInt()}px: gallery and '
          'details fit',
          (tester) async {
            final h = await start(tester, dark: dark, size: size, ratio: 2);
            await h.reveal(key('explore-bd-home'));
            await h.push(ExploreBdRoutes.gallery(division: 'Sylhet'));
            await h.tap(key('explore-bd-layout'));
            await h.settle(300);
            await h.push(ExploreBdRoutes.destination('sundarbans'));
            await h.reveal(key('explore-section-sources'));
            await h.push(ExploreBdRoutes.attraction('sundarbans', 'karamjal'));
            await h.push(ExploreBdRoutes.budget('sundarbans'));
            await finish(h);
          },
        );
      }
    }
  });

  group('loading, empty and error states', () {
    Future<_FakeRepo> pumpWith(
      WidgetTester tester,
      Widget child,
      _FakeRepo repo,
    ) async {
      SharedPreferences.setMockInitialValues({});
      final sp = await SharedPreferences.getInstance();
      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            sharedPreferencesProvider.overrideWithValue(sp),
            exploreRepositoryProvider.overrideWithValue(repo),
            explorePhotosEnabledProvider.overrideWithValue(false),
          ],
          child: MaterialApp(
            theme: AppTheme.light(useGoogleFonts: false),
            home: Scaffold(body: child),
          ),
        ),
      );
      return repo;
    }

    testWidgets('the gallery shows an error with Try again', (tester) async {
      final repo = await pumpWith(
        tester,
        const ExploreBangladeshScreen(),
        _FakeRepo(fail: true),
      );
      await tester.pump();
      expect(find.text('Something went wrong'), findsOneWidget);
      expect(repo.catalogCalls, 1);
      repo.fail = false;
      await tester.tap(find.text('Try again'));
      await tester.pump();
      await tester.pump();
      expect(repo.catalogCalls, 2);
      expect(key('explore-bd-featured'), findsOneWidget);
    });

    testWidgets('the Home section shows loading, then an error to retry', (
      tester,
    ) async {
      final repo = _FakeRepo(fail: true, delay: true);
      await pumpWith(
        tester,
        const SingleChildScrollView(child: ExploreBangladeshHomeSection()),
        repo,
      );
      expect(key('explore-bd-home-loading'), findsOneWidget);
      await tester.pump(const Duration(milliseconds: 100));
      expect(key('explore-bd-home-error'), findsOneWidget);
      repo.fail = false;
      await tester.tap(find.text('Retry'));
      await tester.pump(const Duration(milliseconds: 100));
      expect(key('explore-bd-home-cards'), findsOneWidget);
    });

    testWidgets('an empty catalogue says so', (tester) async {
      await pumpWith(
        tester,
        const SingleChildScrollView(child: ExploreBangladeshHomeSection()),
        _FakeRepo(empty: true),
      );
      await tester.pump();
      expect(find.text('No destinations yet'), findsOneWidget);
    });

    testWidgets('photos fall back calmly when they cannot load', (
      tester,
    ) async {
      await pumpWith(tester, const ExploreBangladeshScreen(), _FakeRepo());
      await tester.pump();
      expect(key('explore-photo-fallback'), findsWidgets);
      expect(tester.takeException(), isNull);
    });
  });
}

/// Repository double for the state tests.
class _FakeRepo implements ExploreRepository {
  _FakeRepo({this.fail = false, this.empty = false, this.delay = false});

  bool fail;
  final bool empty;
  final bool delay;
  int catalogCalls = 0;

  @override
  bool get isDemo => true;

  @override
  Future<ExploreCatalog> loadCatalog() async {
    catalogCalls++;
    if (delay) await Future<void>.delayed(const Duration(milliseconds: 50));
    if (fail) throw const BackendFailure('offline', isNetwork: true);
    if (empty) {
      return ExploreCatalog(categories: [], destinations: [], sources: []);
    }
    return DemoExploreRepository.bundledCatalog();
  }

  @override
  Future<List<String>> loadSaved() async => const [];
  @override
  Future<void> setSaved(String destinationId, {required bool saved}) async {}
  @override
  Future<List<String>> loadRecent() async => const [];
  @override
  Future<void> recordView(String destinationId) async {}
  @override
  Future<List<ExploreShare>> loadShares(String destinationId) async => const [];
  @override
  Future<void> shareWithTrip({
    required String tripId,
    required String destinationId,
    String note = '',
  }) async {}
}
