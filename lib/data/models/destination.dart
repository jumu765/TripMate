import 'package:material_ui/material_ui.dart';

import 'trip.dart';

/// Where a bundled destination photo came from, for its licence credit.
class PhotoCredit {
  const PhotoCredit({
    required this.author,
    required this.license,
    required this.sourceUrl,
  });

  final String author;

  /// Short licence name, e.g. `CC BY-SA 4.0` or `CC0`.
  final String license;

  /// The photo's page on Wikimedia Commons.
  final String sourceUrl;
}

/// A featured place in Bangladesh, shown in the Home carousel.
///
/// This is static, curated guide content bundled with the app (not live
/// data). Real trips to a destination come from the trips repository and
/// are matched with [matchesTrip].
class FeaturedDestination {
  const FeaturedDestination({
    required this.id,
    required this.name,
    required this.location,
    required this.tagline,
    required this.description,
    required this.highlights,
    required this.bestTime,
    required this.gettingThere,
    required this.travelTip,
    required this.imageAsset,
    required this.placeholderColor,
    required this.credit,
    required this.category,
    required this.tripDestination,
    required this.searchTerms,
  });

  final String id;
  final String name;

  /// Area and division, e.g. `Ukhia, Cox's Bazar · Chattogram Division`.
  final String location;

  /// One short line for the carousel.
  final String tagline;
  final String description;
  final List<String> highlights;
  final String bestTime;
  final String gettingThere;
  final String travelTip;

  /// Bundled photo, e.g. `assets/destinations/sajek.jpg`.
  final String imageAsset;

  /// Average (darkened) colour of the photo, shown while it loads.
  final Color placeholderColor;
  final PhotoCredit credit;

  /// Pre-selected when planning a trip here.
  final TripCategory category;

  /// Pre-filled destination text when planning a trip here.
  final String tripDestination;

  /// Lower-case words that identify trips to this place.
  final List<String> searchTerms;

  bool matchesTrip(Trip trip) {
    final text = '${trip.destination} ${trip.title}'.toLowerCase();
    return searchTerms.any(text.contains);
  }
}
