import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:tripmate/data/models/trip.dart';
import 'package:tripmate/features/explore_bd/data/explore_models.dart';
import 'package:tripmate/features/explore_bd/data/explore_repository.dart';
import 'package:tripmate/features/explore_bd/logic/explore_logic.dart';

void main() {
  final catalog = DemoExploreRepository.bundledCatalog();
  ExploreDestination dest(String id) => catalog.byId(id)!;
  List<String> ids(List<ExploreDestination> list) => [
    for (final d in list) d.id,
  ];

  group('bundled content', () {
    test('30–50 destinations covering all eight divisions', () {
      expect(catalog.destinations.length, inInclusiveRange(30, 50));
      expect(
        catalog.destinations.map((d) => d.division).toSet(),
        exploreDivisions.toSet(),
      );
      expect(
        catalog.destinations.map((d) => d.id).toSet().length,
        catalog.destinations.length,
        reason: 'unique ids',
      );
    });

    test('the nine requested categories, in order', () {
      expect(catalog.categories.map((c) => c.name), [
        'Beaches & Islands',
        'Mountains & Hills',
        'Forests & Wildlife',
        'Rivers & Waterfalls',
        'Lakes & Haors',
        'Historical & Archaeological Places',
        'Religious & Cultural Places',
        'Adventure & Outdoor Activities',
        'Tea Gardens & Natural Landscapes',
      ]);
      for (final d in catalog.destinations) {
        for (final c in d.categoryIds) {
          expect(catalog.category(c), isNotNull, reason: '${d.id} → $c');
        }
      }
    });

    test('includes the example destinations', () {
      for (final id in [
        'coxs-bazar', 'inani-beach', 'himchari', 'saint-martins', 'sylhet',
        'jaflong', 'sadapathor', 'bichanakandi', 'ratargul', 'lalakhal',
        'tanguar-haor', 'sajek-valley', 'bandarban', 'nilgiri', 'rangamati',
        'kaptai-lake', 'kuakata', 'sundarbans', 'mahasthangarh', 'paharpur',
        'sixty-dome-mosque', //
      ]) {
        expect(catalog.byId(id), isNotNull, reason: id);
      }
    });

    test('every destination has photographs with full credits', () {
      for (final d in catalog.destinations) {
        expect(d.photos, isNotEmpty, reason: d.id);
        for (final p in [...d.photos, ?d.attractions.firstOrNull?.photo]) {
          expect(p.url, startsWith('https://upload.wikimedia.org/'));
          expect(p.thumbUrl, startsWith('https://upload.wikimedia.org/'));
          expect(p.url, isNot(contains('?')), reason: 'no tracking params');
          expect(
            p.sourceUrl,
            startsWith('https://commons.wikimedia.org/wiki/File:'),
          );
          expect(p.author, isNotEmpty);
          expect(p.license, matches(RegExp(r'^(CC|Public domain|PD)')));
        }
      }
    });

    test('every section of a destination guide is filled', () {
      for (final d in catalog.destinations) {
        expect(d.summary, isNotEmpty, reason: d.id);
        expect(d.whyFamous, isNotEmpty, reason: d.id);
        expect(d.travelGuide('best_time'), isNotNull, reason: d.id);
        expect(d.travelGuide('budget'), isNotNull, reason: d.id);
        expect(d.activities, isNotEmpty, reason: d.id);
        expect(d.transport, isNotEmpty, reason: d.id);
        expect(d.accommodation, isNotEmpty, reason: d.id);
        expect(d.food, isNotEmpty, reason: d.id);
        expect(d.safety, isNotEmpty, reason: d.id);
      }
    });

    test('sourced content names a known source; nothing claims verified', () {
      for (final d in catalog.destinations) {
        if (d.introduction.isNotEmpty) {
          expect(catalog.source(d.introSourceId), isNotNull, reason: d.id);
        }
        if (d.history.isNotEmpty) {
          expect(catalog.source(d.historySourceId), isNotNull, reason: d.id);
        }
        if (d.location != null) {
          expect(catalog.source(d.coordinatesSourceId), isNotNull);
          expect(d.location!.latitude, inInclusiveRange(20.5, 26.7));
          expect(d.location!.longitude, inInclusiveRange(88, 92.8));
        }
        expect(d.verification, isNot(ExploreVerification.verified));
        expect(d.lastVerifiedOn, isNull);
        for (final id in d.sourceIds) {
          expect(catalog.source(id), isNotNull, reason: '${d.id} → $id');
        }
        for (final g in [...d.transport, ...d.food, ...d.safety]) {
          expect(g.verification, ExploreVerification.unverified);
        }
      }
      for (final s in catalog.sources) {
        expect(s.url, startsWith('https://'));
        expect(s.retrievedOn, isNotNull);
      }
    });

    test('no prices, phone numbers or travel times are stated', () {
      final price = RegExp(
        r'(৳|\bBDT\b|\bTk\.?\s?\d|\d+\s?taka)',
        caseSensitive: false,
      );
      final phone = RegExp(r'\+?880[\d\s-]{6,}|\b01\d{9}\b');
      final duration = RegExp(
        r'\b\d+(\.\d+)?\s?(hours?|hrs?|minutes?|mins?)\b',
      );
      for (final d in catalog.destinations) {
        for (final g in [
          ...d.travelGuides, ...d.transport, ...d.accommodation, ...d.food,
          ...d.safety, ...d.activities, //
        ]) {
          final text = '${g.title} ${g.body}';
          expect(price.hasMatch(text), isFalse, reason: '${d.id}: $text');
          expect(phone.hasMatch(text), isFalse, reason: '${d.id}: $text');
          expect(duration.hasMatch(text), isFalse, reason: '${d.id}: $text');
        }
      }
    });

    test("Cox's Bazar lists its nearby attractions", () {
      final names = dest('coxs-bazar').attractions.map((a) => a.name);
      expect(
        names,
        containsAll([
          'Laboni Beach',
          'Inani Beach',
          'Himchari',
          'Marine Drive',
        ]),
      );
    });

    test('the database migration loads the same destinations', () {
      final sql = File(
        'supabase/migrations/20261214000013_explore_bangladesh_content.sql',
      ).readAsStringSync();
      for (final d in catalog.destinations) {
        expect(sql, contains("('${d.id}', "), reason: d.id);
      }
      expect(sql, contains('on conflict (id) do nothing'));
      expect(sql, isNot(contains('delete from')));
      expect(sql, isNot(contains('truncate')));
    });
  });

  group('search and filters', () {
    test('finds by name, other name, district and attraction', () {
      expect(
        ids(filterDestinations(catalog, const ExploreFilter(text: 'jaflong')))
            .first,
        'jaflong',
      );
      expect(
        ids(filterDestinations(catalog, const ExploreFilter(text: 'St Martin')))
            .first,
        'saint-martins',
      );
      expect(
        ids(filterDestinations(catalog, const ExploreFilter(text: 'coxs')))
            .first,
        'coxs-bazar',
      );
      expect(
        ids(
          filterDestinations(catalog, const ExploreFilter(text: 'Sunamganj')),
        ),
        contains('tanguar-haor'),
      );
      expect(
        ids(filterDestinations(catalog, const ExploreFilter(text: 'laboni'))),
        ['coxs-bazar'],
      );
      expect(
        filterDestinations(catalog, const ExploreFilter(text: 'xyzzy')),
        isEmpty,
      );
    });

    test('a name match ranks above a district match', () {
      final r = ids(
        filterDestinations(catalog, const ExploreFilter(text: 'sylhet')),
      );
      expect(r.first, 'sylhet');
      expect(r, contains('jaflong'));
    });

    test('filters by category, division and favourites', () {
      final beaches = filterDestinations(
        catalog,
        const ExploreFilter(categoryId: 'beaches'),
      );
      expect(beaches, isNotEmpty);
      expect(beaches.every((d) => d.categoryIds.contains('beaches')), isTrue);
      expect(ids(beaches), containsAll(['coxs-bazar', 'kuakata']));

      final khulna = filterDestinations(
        catalog,
        const ExploreFilter(division: 'Khulna'),
      );
      expect(khulna.every((d) => d.division == 'Khulna'), isTrue);
      expect(ids(khulna), contains('sundarbans'));

      final saved = filterDestinations(
        catalog,
        const ExploreFilter(savedOnly: true),
        saved: {'jaflong', 'kuakata'},
      );
      expect(ids(saved).toSet(), {'jaflong', 'kuakata'});

      final combined = filterDestinations(
        catalog,
        const ExploreFilter(
          categoryId: 'rivers',
          division: 'Sylhet',
          text: 'stone',
        ),
      );
      expect(combined, isEmpty, reason: 'text must also match');
      expect(
        ids(
          filterDestinations(
            catalog,
            const ExploreFilter(categoryId: 'rivers', division: 'Sylhet'),
          ),
        ),
        containsAll(['jaflong', 'sadapathor', 'bichanakandi', 'lalakhal']),
      );
    });

    test('without search text, popular destinations come first', () {
      final all = filterDestinations(catalog, const ExploreFilter());
      expect(all.length, catalog.destinations.length);
      expect(all.first.id, catalog.popular.first.id);
      expect(const ExploreFilter().isActive, isFalse);
      expect(const ExploreFilter(text: ' ').isActive, isFalse);
      expect(const ExploreFilter(division: 'Dhaka').isActive, isTrue);
    });

    test('normalizes punctuation and case', () {
      expect(normalizeSearch("  Cox's   BAZAR! "), 'coxs bazar');
    });
  });

  group('distances', () {
    const dhaka = GeoPoint(23.8103, 90.4125);
    const chattogram = GeoPoint(22.3569, 91.7832);

    test('great-circle distance', () {
      expect(straightLineKm(dhaka, chattogram), closeTo(214, 3));
      expect(straightLineKm(dhaka, dhaka), 0);
    });

    test('labels are explicit about being straight-line', () {
      expect(straightLineLabel(dhaka, chattogram), '≈ 214 km straight-line');
      expect(
        straightLineLabel(dhaka, const GeoPoint(23.8105, 90.4126)),
        '< 1 km straight-line',
      );
      expect(straightLineLabel(null, dhaka), isNull);
      expect(straightLineLabel(dhaka, null), isNull);
    });
  });

  group('budget estimator', () {
    test('adds up the parts and the contingency', () {
      final e = TripBudgetEstimate.of(
        const TripBudgetInput(
          travellers: 4,
          nights: 2,
          stayPerNightCents: 600000, // ৳6,000 per night for the group
          foodPerPersonPerDayCents: 80000,
          transportPerPersonCents: 150000,
          activitiesPerPersonCents: 50000,
          otherCents: 100000,
          contingencyPercent: 10,
        ),
      );
      expect(e.days, 3);
      expect(e.stayCents, 1200000);
      expect(e.foodCents, 80000 * 4 * 3);
      expect(e.transportCents, 600000);
      expect(e.activitiesCents, 200000);
      expect(e.subtotalCents, 1200000 + 960000 + 600000 + 200000 + 100000);
      expect(e.contingencyCents, 306000);
      expect(e.totalCents, 3366000);
      expect(e.perPersonCents, 841500);
    });

    test('rounds the per-person share up, never down', () {
      final e = TripBudgetEstimate.of(
        const TripBudgetInput(
          travellers: 3,
          nights: 0,
          otherCents: 1000,
          contingencyPercent: 0,
        ),
      );
      expect(e.days, 1);
      expect(e.totalCents, 1000);
      expect(e.perPersonCents, 334);
      expect(e.perPersonCents * 3, greaterThanOrEqualTo(e.totalCents));
    });

    test('clamps nonsense input', () {
      final e = TripBudgetEstimate.of(
        const TripBudgetInput(
          travellers: 0,
          nights: -3,
          foodPerPersonPerDayCents: 100,
          contingencyPercent: 500,
          otherCents: 1000,
        ),
      );
      expect(e.travellers, 1);
      expect(e.days, 1);
      expect(e.contingencyCents, (1100 * 0.5).round());
      expect(TripBudgetEstimate.of(const TripBudgetInput()).totalCents, 0);
    });
  });

  test('every category maps to a real trip type', () {
    for (final c in catalog.categories) {
      expect(
        TripCategory.values.map((t) => t.name),
        contains(tripCategoryNameFor(c.id)),
      );
    }
    expect(tripCategoryNameFor('beaches'), 'beach');
    expect(tripCategoryNameFor('historical'), 'cultural');
  });

  test('parses Supabase rows (embedded relations, flat image columns)', () {
    final d = ExploreDestination.fromJson({
      'id': 'x',
      'name': 'X Beach',
      'district': 'Cox\'s Bazar',
      'division': 'Chattogram',
      'primary_category_id': 'beaches',
      'summary': 's',
      'latitude': '21.5',
      'longitude': 92.0,
      'categories': [
        {'category_id': 'adventure'},
        {'category_id': 'beaches'},
      ],
      'sources': [
        {'source_id': 'src'},
      ],
      'images': [
        {
          'url': 'https://upload.wikimedia.org/b.jpg',
          'author': 'B',
          'license': 'CC0',
          'source_url': 'https://commons.wikimedia.org/wiki/File:B.jpg',
          'sort_order': 1,
        },
        {
          'url': 'https://upload.wikimedia.org/a.jpg',
          'thumb_url': 'https://upload.wikimedia.org/a-small.jpg',
          'author': 'A',
          'license': 'CC BY-SA 4.0',
          'source_url': 'https://commons.wikimedia.org/wiki/File:A.jpg',
          'sort_order': 0,
        },
      ],
      'attractions': [
        {
          'id': 'pt',
          'name': 'Point',
          'image_url': 'https://upload.wikimedia.org/p.jpg',
          'image_author': 'P',
          'image_license': 'CC0',
          'image_source_url': 'https://commons.wikimedia.org/wiki/File:P.jpg',
          'verification_status': 'source_cited',
        },
      ],
      'travel_guides': [
        {'topic': 'budget', 'title': 'B', 'body': 'b', 'sort_order': 1},
        {'topic': 'best_time', 'title': 'T', 'body': 't', 'sort_order': 0},
      ],
    });
    expect(d.categoryIds, ['beaches', 'adventure'], reason: 'primary first');
    expect(d.sourceIds, ['src']);
    expect(d.location!.latitude, 21.5);
    expect(d.photos.map((p) => p.author), ['A', 'B'], reason: 'sorted');
    expect(d.photos.last.thumbUrl, d.photos.last.url, reason: 'falls back');
    expect(d.attractions.single.photo!.author, 'P');
    expect(d.attractions.single.verification, ExploreVerification.sourceCited);
    expect(d.attractions.single.destinationId, 'x');
    expect(d.travelGuide('best_time')!.title, 'T');
    expect(d.travelGuides.first.kind, 'best_time');
    expect(d.tripDestination, 'X Beach, Cox\'s Bazar');
    expect(
      dest('coxs-bazar').tripDestination,
      "Cox's Bazar, Chattogram Division",
    );
  });
}
