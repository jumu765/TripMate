// Pure logic for Explore Bangladesh: search and filters, distances and the
// trip budget estimator. No Flutter imports, so it is unit tested directly.

import 'dart:math' as math;

import '../data/explore_models.dart';

// ------------------------------------------------------------------ search --

/// The gallery's search text and filters.
class ExploreFilter {
  const ExploreFilter({
    this.text = '',
    this.categoryId,
    this.division,
    this.savedOnly = false,
  });

  final String text;
  final String? categoryId;
  final String? division;
  final bool savedOnly;

  bool get isActive =>
      text.trim().isNotEmpty ||
      categoryId != null ||
      division != null ||
      savedOnly;

  ExploreFilter copyWith({
    String? text,
    String? Function()? categoryId,
    String? Function()? division,
    bool? savedOnly,
  }) => ExploreFilter(
    text: text ?? this.text,
    categoryId: categoryId == null ? this.categoryId : categoryId(),
    division: division == null ? this.division : division(),
    savedOnly: savedOnly ?? this.savedOnly,
  );
}

/// Lower case, without apostrophes or punctuation, single spaces.
String normalizeSearch(String s) => s
    .toLowerCase()
    .replaceAll(RegExp(r"['’`]"), '')
    .replaceAll(RegExp(r'[^a-z0-9ঀ-৿]+'), ' ')
    .trim();

/// Destinations matching [filter]. With search text, the best matches come
/// first (name, then other names, district, attractions); otherwise
/// popular destinations first, then by name.
List<ExploreDestination> filterDestinations(
  ExploreCatalog catalog,
  ExploreFilter filter, {
  Set<String> saved = const {},
}) {
  final tokens = normalizeSearch(filter.text)
      .split(' ')
      .where((t) => t.isNotEmpty)
      .toList();
  final scored = <(ExploreDestination, int)>[];
  for (final d in catalog.destinations) {
    if (filter.categoryId != null &&
        !d.categoryIds.contains(filter.categoryId)) {
      continue;
    }
    if (filter.division != null && d.division != filter.division) continue;
    if (filter.savedOnly && !saved.contains(d.id)) continue;
    if (tokens.isEmpty) {
      scored.add((d, 0));
      continue;
    }
    final score = _score(d, catalog, tokens);
    if (score > 0) scored.add((d, score));
  }
  scored.sort((a, b) {
    final byScore = b.$2.compareTo(a.$2);
    if (byScore != 0) return byScore;
    final ra = a.$1.popularityRank ?? 1 << 20;
    final rb = b.$1.popularityRank ?? 1 << 20;
    if (ra != rb) return ra.compareTo(rb);
    return a.$1.name.compareTo(b.$1.name);
  });
  return [for (final s in scored) s.$1];
}

/// 0 when any token is missing; higher for better places to match.
int _score(ExploreDestination d, ExploreCatalog c, List<String> tokens) {
  final name = normalizeSearch(d.name);
  final others = normalizeSearch(d.altNames.join(' '));
  final place = normalizeSearch(
    '${d.district} ${d.upazila ?? ''} ${d.division}',
  );
  final attractions = normalizeSearch(
    d.attractions.map((a) => a.name).join(' '),
  );
  final categories = normalizeSearch(
    d.categoryIds.map((id) => c.category(id)?.name ?? '').join(' '),
  );
  var total = 0;
  for (final t in tokens) {
    final int s;
    if (name.startsWith(t)) {
      s = 60;
    } else if (_hasWord(name, t)) {
      s = 50;
    } else if (_hasWord(others, t)) {
      s = 40;
    } else if (_hasWord(place, t)) {
      s = 30;
    } else if (_hasWord(attractions, t)) {
      s = 20;
    } else if (_hasWord(categories, t)) {
      s = 10;
    } else {
      return 0;
    }
    total += s;
  }
  return total;
}

/// True when a word in [text] starts with [token] ("cox" matches "coxs").
bool _hasWord(String text, String token) =>
    text.split(' ').any((w) => w.startsWith(token));

// --------------------------------------------------------------- distances --

/// Great-circle ("as the crow flies") distance in kilometres.
double straightLineKm(GeoPoint a, GeoPoint b) {
  const r = 6371.0;
  double rad(double d) => d * math.pi / 180;
  final dLat = rad(b.latitude - a.latitude);
  final dLng = rad(b.longitude - a.longitude);
  final h =
      math.pow(math.sin(dLat / 2), 2) +
      math.cos(rad(a.latitude)) *
          math.cos(rad(b.latitude)) *
          math.pow(math.sin(dLng / 2), 2);
  return 2 * r * math.asin(math.min(1, math.sqrt(h)));
}

/// "≈ 23 km straight-line", or null without coordinates for both points.
/// Road distances are longer and are deliberately not estimated.
String? straightLineLabel(
  GeoPoint? a,
  GeoPoint? b, {
  ExploreLang lang = ExploreLang.en,
}) {
  if (a == null || b == null) return null;
  final km = straightLineKm(a, b);
  if (lang == ExploreLang.bn) {
    if (km < 1) return 'সরলরেখায় ১ কিমি-র কম';
    return 'সরলরেখায় প্রায় ${bengaliDigits('${km.round()}')} কিমি';
  }
  if (km < 1) return '< 1 km straight-line';
  return '≈ ${km.round()} km straight-line';
}

/// Western digits written as Bangla digits (১২৩).
String bengaliDigits(String s) {
  const bn = ['০', '১', '২', '৩', '৪', '৫', '৬', '৭', '৮', '৯'];
  return s.replaceAllMapped(
    RegExp('[0-9]'),
    (m) => bn[m[0]!.codeUnitAt(0) - 48],
  );
}

// ------------------------------------------------------------------ budget --

/// What the traveller expects to pay (amounts in poisha, i.e. cents).
/// TripMate does not suggest prices: every amount comes from the user.
class TripBudgetInput {
  const TripBudgetInput({
    this.travellers = 1,
    this.nights = 1,
    this.stayPerNightCents = 0,
    this.foodPerPersonPerDayCents = 0,
    this.transportPerPersonCents = 0,
    this.activitiesPerPersonCents = 0,
    this.otherCents = 0,
    this.contingencyPercent = 10,
  });

  final int travellers;
  final int nights;

  /// Accommodation for the whole group, per night.
  final int stayPerNightCents;
  final int foodPerPersonPerDayCents;

  /// Return travel, per person.
  final int transportPerPersonCents;

  /// Tickets, guides and boats, per person.
  final int activitiesPerPersonCents;

  /// Anything else, for the whole group.
  final int otherCents;

  /// Extra margin for the unexpected, 0–50 %.
  final int contingencyPercent;
}

class TripBudgetEstimate {
  const TripBudgetEstimate({
    required this.days,
    required this.stayCents,
    required this.foodCents,
    required this.transportCents,
    required this.activitiesCents,
    required this.otherCents,
    required this.contingencyCents,
    required this.travellers,
  });

  /// Calendar days (nights + 1; a day trip is 1 day).
  final int days;
  final int stayCents;
  final int foodCents;
  final int transportCents;
  final int activitiesCents;
  final int otherCents;
  final int contingencyCents;
  final int travellers;

  int get subtotalCents =>
      stayCents + foodCents + transportCents + activitiesCents + otherCents;
  int get totalCents => subtotalCents + contingencyCents;

  /// Rounded up so the group never collects too little.
  int get perPersonCents =>
      travellers <= 0 ? totalCents : (totalCents / travellers).ceil();

  static TripBudgetEstimate of(TripBudgetInput i) {
    final travellers = i.travellers.clamp(1, 100);
    final nights = i.nights.clamp(0, 60);
    final days = nights + 1;
    final stay = i.stayPerNightCents * nights;
    final food = i.foodPerPersonPerDayCents * travellers * days;
    final transport = i.transportPerPersonCents * travellers;
    final activities = i.activitiesPerPersonCents * travellers;
    final subtotal = stay + food + transport + activities + i.otherCents;
    final pct = i.contingencyPercent.clamp(0, 50);
    return TripBudgetEstimate(
      days: days,
      stayCents: stay,
      foodCents: food,
      transportCents: transport,
      activitiesCents: activities,
      otherCents: i.otherCents,
      contingencyCents: (subtotal * pct / 100).round(),
      travellers: travellers,
    );
  }
}

// ---------------------------------------------------------- trip mapping --

/// The trip type used when planning a trip from an Explore category.
String tripCategoryNameFor(String exploreCategoryId) =>
    switch (exploreCategoryId) {
      'beaches' => 'beach',
      'mountains' || 'tea' => 'mountain',
      'forests' => 'forest',
      'historical' || 'religious' => 'cultural',
      _ => 'adventure',
    };
