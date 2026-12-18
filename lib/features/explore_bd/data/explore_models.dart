// Explore Bangladesh data models.
//
// Independent of the Featured Destinations banner (lib/data/models/
// destination.dart): nothing here is shared with it.
//
// The same parser reads the bundled demo content and Supabase rows, which
// use the same snake_case column names (see migration 012).

/// The eight administrative divisions, in alphabetical order.
const exploreDivisions = [
  'Barishal',
  'Chattogram',
  'Dhaka',
  'Khulna',
  'Mymensingh',
  'Rajshahi',
  'Rangpur',
  'Sylhet',
];

/// Language of destination content.
enum ExploreLang {
  en('English'),
  bn('বাংলা');

  const ExploreLang(this.label);
  final String label;

  static ExploreLang parse(Object? v) => v == 'bn' ? bn : en;
}

/// [en] in English; in Bangla, [bn], or null when there is English text
/// but no Bangla translation for it (the UI then says so instead of
/// silently showing the wrong language). Empty English stays empty.
String? exploreText(ExploreLang lang, String en, String? bn) {
  if (lang == ExploreLang.en || en.isEmpty) return en;
  return (bn == null || bn.isEmpty) ? null : bn;
}

/// How far a piece of content can be trusted.
enum ExploreVerification {
  /// Checked by an editor on [lastVerifiedOn].
  verified('Verified'),

  /// Quoted from a cited source; not checked on the ground.
  sourceCited('From a cited source'),

  /// TripMate's general guidance; check locally before relying on it.
  unverified('Unverified guidance');

  const ExploreVerification(this.label);
  final String label;

  static ExploreVerification parse(Object? v) => switch (v) {
    'verified' => verified,
    'source_cited' => sourceCited,
    _ => unverified,
  };
}

class ExploreCategory {
  const ExploreCategory({
    required this.id,
    required this.name,
    required this.description,
    required this.icon,
    this.sortOrder = 0,
    this.nameBn,
    this.descriptionBn,
  });

  factory ExploreCategory.fromJson(Map<String, dynamic> j) => ExploreCategory(
    id: j['id'] as String,
    name: j['name'] as String,
    nameBn: j['name_bn'] as String?,
    description: (j['description'] as String?) ?? '',
    descriptionBn: j['description_bn'] as String?,
    icon: (j['icon'] as String?) ?? 'map',
    sortOrder: (j['sort_order'] as num?)?.toInt() ?? 0,
  );

  final String id;
  final String name;
  final String description;
  final String? nameBn;
  final String? descriptionBn;

  String? nameIn(ExploreLang lang) => exploreText(lang, name, nameBn);

  /// A Lucide icon name (mapped to an icon in the UI).
  final String icon;
  final int sortOrder;
}

/// Where a piece of content came from.
class ExploreSource {
  const ExploreSource({
    required this.id,
    required this.title,
    required this.publisher,
    required this.url,
    required this.license,
    this.retrievedOn,
  });

  factory ExploreSource.fromJson(Map<String, dynamic> j) => ExploreSource(
    id: j['id'] as String,
    title: j['title'] as String,
    publisher: (j['publisher'] as String?) ?? '',
    url: j['url'] as String,
    license: (j['license'] as String?) ?? '',
    retrievedOn: _date(j['retrieved_on']),
  );

  final String id;
  final String title;
  final String publisher;
  final String url;
  final String license;
  final DateTime? retrievedOn;
}

/// A photograph with its credit (all are Wikimedia Commons files).
class ExplorePhoto {
  const ExplorePhoto({
    required this.url,
    required this.thumbUrl,
    required this.author,
    required this.license,
    required this.sourceUrl,
    this.caption = '',
    this.licenseUrl = '',
  });

  static ExplorePhoto? fromJson(Map<String, dynamic>? j) {
    if (j == null || j['url'] == null) return null;
    return ExplorePhoto(
      url: j['url'] as String,
      thumbUrl: (j['thumb_url'] as String?) ?? j['url'] as String,
      caption: (j['caption'] as String?) ?? '',
      author: (j['author'] as String?) ?? 'Unknown author',
      license: (j['license'] as String?) ?? '',
      licenseUrl: (j['license_url'] as String?) ?? '',
      sourceUrl: (j['source_url'] as String?) ?? j['url'] as String,
    );
  }

  final String url;

  /// A smaller rendition for cards.
  final String thumbUrl;
  final String caption;
  final String author;
  final String license;
  final String licenseUrl;

  /// The Commons file page (credit link).
  final String sourceUrl;

  String get credit => '$author · $license';
}

/// One entry of guidance (activity, transport, stay, food, safety...).
class ExploreGuide {
  const ExploreGuide({
    required this.title,
    required this.body,
    this.kind,
    this.sourceId,
    this.verification = ExploreVerification.unverified,
    this.lastVerifiedOn,
    this.sortOrder = 0,
    this.titleBn,
    this.bodyBn,
  });

  factory ExploreGuide.fromJson(Map<String, dynamic> j) => ExploreGuide(
    title: (j['title'] ?? j['name']) as String,
    body: ((j['body'] ?? j['description']) as String?) ?? '',
    titleBn: (j['title_bn'] ?? j['name_bn']) as String?,
    bodyBn: (j['body_bn'] ?? j['description_bn']) as String?,
    kind: (j['topic'] ?? j['mode']) as String?,
    sourceId: j['source_id'] as String?,
    verification: ExploreVerification.parse(j['verification_status']),
    lastVerifiedOn: _date(j['last_verified_on']),
    sortOrder: (j['sort_order'] as num?)?.toInt() ?? 0,
  );

  final String title;
  final String body;
  final String? titleBn;
  final String? bodyBn;

  String? titleIn(ExploreLang lang) => exploreText(lang, title, titleBn);
  String? bodyIn(ExploreLang lang) => exploreText(lang, body, bodyBn);

  /// The travel guide topic (best_time, budget...) or transport mode.
  final String? kind;
  final String? sourceId;
  final ExploreVerification verification;
  final DateTime? lastVerifiedOn;
  final int sortOrder;
}

/// A latitude / longitude pair.
class GeoPoint {
  const GeoPoint(this.latitude, this.longitude);
  final double latitude;
  final double longitude;

  static GeoPoint? fromJson(Map<String, dynamic> j) {
    final lat = j['latitude'], lng = j['longitude'];
    if (lat == null || lng == null) return null;
    return GeoPoint(_num(lat), _num(lng));
  }
}

class ExploreAttraction {
  const ExploreAttraction({
    required this.id,
    required this.destinationId,
    required this.name,
    required this.description,
    this.categoryId,
    this.descriptionSourceId,
    this.location,
    this.coordinatesSourceId,
    this.photo,
    this.verification = ExploreVerification.unverified,
    this.lastVerifiedOn,
    this.sortOrder = 0,
    this.nameBn,
    this.descriptionBn,
  });

  factory ExploreAttraction.fromJson(
    Map<String, dynamic> j,
    String destinationId,
  ) {
    final nested = j['image'];
    final photo = nested is Map<String, dynamic>
        ? ExplorePhoto.fromJson(nested)
        : ExplorePhoto.fromJson(
            j['image_url'] == null
                ? null
                : {
                    'url': j['image_url'],
                    'thumb_url': j['image_thumb_url'],
                    'author': j['image_author'],
                    'license': j['image_license'],
                    'source_url': j['image_source_url'],
                  },
          );
    return ExploreAttraction(
      id: j['id'] as String,
      destinationId: (j['destination_id'] as String?) ?? destinationId,
      name: j['name'] as String,
      nameBn: j['name_bn'] as String?,
      description: (j['description'] as String?) ?? '',
      descriptionBn: j['description_bn'] as String?,
      categoryId: j['category_id'] as String?,
      descriptionSourceId: j['description_source_id'] as String?,
      location: GeoPoint.fromJson(j),
      coordinatesSourceId: j['coordinates_source_id'] as String?,
      photo: photo,
      verification: ExploreVerification.parse(j['verification_status']),
      lastVerifiedOn: _date(j['last_verified_on']),
      sortOrder: (j['sort_order'] as num?)?.toInt() ?? 0,
    );
  }

  final String id;
  final String destinationId;
  final String name;
  final String description;
  final String? nameBn;
  final String? descriptionBn;
  final String? categoryId;

  String? nameIn(ExploreLang lang) => exploreText(lang, name, nameBn);
  String? descriptionIn(ExploreLang lang) =>
      exploreText(lang, description, descriptionBn);
  final String? descriptionSourceId;
  final GeoPoint? location;
  final String? coordinatesSourceId;
  final ExplorePhoto? photo;
  final ExploreVerification verification;
  final DateTime? lastVerifiedOn;
  final int sortOrder;
}

class ExploreDestination {
  const ExploreDestination({
    required this.id,
    required this.name,
    required this.district,
    required this.division,
    required this.primaryCategoryId,
    required this.categoryIds,
    required this.summary,
    this.altNames = const [],
    this.upazila,
    this.whyFamous = '',
    this.introduction = '',
    this.introSourceId,
    this.history = '',
    this.historySourceId,
    this.location,
    this.coordinatesSourceId,
    this.isFeatured = false,
    this.popularityRank,
    this.verification = ExploreVerification.unverified,
    this.lastVerifiedOn,
    this.sourceIds = const [],
    this.photos = const [],
    this.attractions = const [],
    this.activities = const [],
    this.travelGuides = const [],
    this.transport = const [],
    this.accommodation = const [],
    this.food = const [],
    this.safety = const [],
    this.nameBn,
    this.districtBn,
    this.upazilaBn,
    this.divisionBn,
    this.summaryBn,
    this.whyFamousBn,
    this.introductionBn,
    this.historyBn,
  });

  factory ExploreDestination.fromJson(Map<String, dynamic> j) {
    final id = j['id'] as String;
    List<ExploreGuide> guides(String key) =>
        _sorted(_list(j[key]).map(ExploreGuide.fromJson), (g) => g.sortOrder);
    final categoryIds = j['category_ids'] is List
        ? (j['category_ids'] as List).cast<String>()
        : _list(j['categories']).map((c) => c['category_id'] as String);
    final primary = j['primary_category_id'] as String;
    return ExploreDestination(
      id: id,
      name: j['name'] as String,
      altNames: ((j['alt_names'] as List?) ?? const []).cast<String>(),
      district: j['district'] as String,
      upazila: j['upazila'] as String?,
      division: j['division'] as String,
      primaryCategoryId: primary,
      // Primary category first, the rest in their stored order.
      categoryIds: [primary, ...categoryIds.where((c) => c != primary)],
      summary: j['summary'] as String,
      whyFamous: (j['why_famous'] as String?) ?? '',
      introduction: (j['introduction'] as String?) ?? '',
      introSourceId: j['intro_source_id'] as String?,
      history: (j['history'] as String?) ?? '',
      historySourceId: j['history_source_id'] as String?,
      nameBn: j['name_bn'] as String?,
      districtBn: j['district_bn'] as String?,
      upazilaBn: j['upazila_bn'] as String?,
      divisionBn: j['division_bn'] as String?,
      summaryBn: j['summary_bn'] as String?,
      whyFamousBn: j['why_famous_bn'] as String?,
      introductionBn: j['introduction_bn'] as String?,
      historyBn: j['history_bn'] as String?,
      location: GeoPoint.fromJson(j),
      coordinatesSourceId: j['coordinates_source_id'] as String?,
      isFeatured: (j['is_featured'] as bool?) ?? false,
      popularityRank: (j['popularity_rank'] as num?)?.toInt(),
      verification: ExploreVerification.parse(j['verification_status']),
      lastVerifiedOn: _date(j['last_verified_on']),
      sourceIds: j['source_ids'] is List
          ? (j['source_ids'] as List).cast<String>()
          : _list(j['sources']).map((s) => s['source_id'] as String).toList(),
      photos: [
        for (final p in _sorted(
          _list(j['images']),
          (p) => (p['sort_order'] as num?)?.toInt() ?? 0,
        ))
          ?ExplorePhoto.fromJson(p),
      ],
      attractions: _sorted(
        _list(j['attractions']).map((a) => ExploreAttraction.fromJson(a, id)),
        (a) => a.sortOrder,
      ),
      activities: guides('activities'),
      travelGuides: guides('travel_guides'),
      transport: guides('transport_guides'),
      accommodation: guides('accommodation_guides'),
      food: guides('food_guides'),
      safety: guides('safety_tips'),
    );
  }

  final String id;
  final String name;
  final List<String> altNames;
  final String district;
  final String? upazila;
  final String division;
  final String primaryCategoryId;

  /// All categories, primary first.
  final List<String> categoryIds;

  /// One line for cards.
  final String summary;
  final String whyFamous;

  /// Quoted from [introSourceId] (empty when there is no source).
  final String introduction;
  final String? introSourceId;
  final String history;
  final String? historySourceId;
  final GeoPoint? location;
  final String? coordinatesSourceId;
  final bool isFeatured;

  /// Editorial ranking for "Popular" (null = not ranked).
  final int? popularityRank;
  final ExploreVerification verification;
  final DateTime? lastVerifiedOn;
  final List<String> sourceIds;
  final List<ExplorePhoto> photos;
  final List<ExploreAttraction> attractions;
  final List<ExploreGuide> activities;
  final List<ExploreGuide> travelGuides;
  final List<ExploreGuide> transport;
  final List<ExploreGuide> accommodation;
  final List<ExploreGuide> food;
  final List<ExploreGuide> safety;

  // Bangla versions (null = not translated yet).
  final String? nameBn;
  final String? districtBn;
  final String? upazilaBn;
  final String? divisionBn;
  final String? summaryBn;
  final String? whyFamousBn;
  final String? introductionBn;
  final String? historyBn;

  String? nameIn(ExploreLang lang) => exploreText(lang, name, nameBn);
  String? summaryIn(ExploreLang lang) => exploreText(lang, summary, summaryBn);
  String? whyFamousIn(ExploreLang lang) =>
      exploreText(lang, whyFamous, whyFamousBn);
  String? introductionIn(ExploreLang lang) =>
      exploreText(lang, introduction, introductionBn);
  String? historyIn(ExploreLang lang) => exploreText(lang, history, historyBn);
  String? districtIn(ExploreLang lang) =>
      exploreText(lang, district, districtBn);
  String? divisionIn(ExploreLang lang) =>
      exploreText(lang, division, divisionBn);

  /// [locationLabel] in [lang]; null when a Bangla place name is missing.
  String? locationLabelIn(ExploreLang lang) {
    if (lang == ExploreLang.en) return locationLabel;
    final d = districtIn(lang);
    if (d == null) return null;
    if (upazila == null || upazila == district) return d;
    final u = exploreText(lang, upazila!, upazilaBn);
    return u == null ? null : '$u, $d';
  }

  ExplorePhoto? get coverPhoto => photos.isEmpty ? null : photos.first;

  /// "Teknaf, Cox's Bazar" (upazila when known, then district).
  String get locationLabel =>
      upazila == null || upazila == district ? district : '$upazila, $district';

  /// What goes in a trip's destination field.
  String get tripDestination => name.contains(district)
      ? '$name, $division Division'
      : '$name, $district';

  ExploreGuide? travelGuide(String topic) {
    for (final g in travelGuides) {
      if (g.kind == topic) return g;
    }
    return null;
  }

  ExploreAttraction? attraction(String attractionId) {
    for (final a in attractions) {
      if (a.id == attractionId) return a;
    }
    return null;
  }
}

/// Everything published, loaded once per session.
class ExploreCatalog {
  ExploreCatalog({
    required List<ExploreCategory> categories,
    required List<ExploreDestination> destinations,
    required List<ExploreSource> sources,
  }) : categories = _sorted(categories, (c) => c.sortOrder),
       destinations = List.unmodifiable(destinations),
       _sources = {for (final s in sources) s.id: s},
       _byId = {for (final d in destinations) d.id: d},
       _categories = {for (final c in categories) c.id: c};

  /// Parses the bundled demo content (same shape as the database rows).
  factory ExploreCatalog.fromJson(Map<String, dynamic> j) => ExploreCatalog(
    categories: _list(j['categories']).map(ExploreCategory.fromJson).toList(),
    sources: _list(j['sources']).map(ExploreSource.fromJson).toList(),
    destinations: _list(j['destinations'])
        .map(ExploreDestination.fromJson)
        .toList(),
  );

  final List<ExploreCategory> categories;
  final List<ExploreDestination> destinations;
  final Map<String, ExploreSource> _sources;
  final Map<String, ExploreDestination> _byId;
  final Map<String, ExploreCategory> _categories;

  ExploreDestination? byId(String id) => _byId[id];
  ExploreCategory? category(String? id) => id == null ? null : _categories[id];
  ExploreSource? source(String? id) => id == null ? null : _sources[id];
  Iterable<ExploreSource> get sources => _sources.values;

  List<ExploreDestination> get featured =>
      destinations.where((d) => d.isFeatured).toList();

  /// Ranked destinations, most popular first.
  List<ExploreDestination> get popular =>
      destinations.where((d) => d.popularityRank != null).toList()
        ..sort((a, b) => a.popularityRank!.compareTo(b.popularityRank!));

  /// Destinations in [ids] order, skipping unknown ids.
  List<ExploreDestination> pick(Iterable<String> ids) => [
    for (final id in ids) ?_byId[id],
  ];
}

/// A destination shared with a trip's members.
class ExploreShare {
  const ExploreShare({
    required this.id,
    required this.tripId,
    required this.destinationId,
    required this.sharedBy,
    required this.createdAt,
    this.note = '',
  });

  factory ExploreShare.fromJson(Map<String, dynamic> j) => ExploreShare(
    id: j['id'] as String,
    tripId: j['trip_id'] as String,
    destinationId: j['destination_id'] as String,
    sharedBy: j['shared_by'] as String,
    note: (j['note'] as String?) ?? '',
    createdAt: DateTime.parse(j['created_at'] as String).toLocal(),
  );

  final String id;
  final String tripId;
  final String destinationId;
  final String sharedBy;
  final String note;
  final DateTime createdAt;
}

// ------------------------------------------------------------------ helpers

List<Map<String, dynamic>> _list(Object? v) =>
    v is List ? v.cast<Map<String, dynamic>>() : const [];

List<T> _sorted<T>(Iterable<T> items, int Function(T) key) =>
    List.unmodifiable(items.toList()..sort((a, b) => key(a).compareTo(key(b))));

double _num(Object v) => v is num ? v.toDouble() : double.parse(v as String);

DateTime? _date(Object? v) => v is String ? DateTime.tryParse(v) : null;
