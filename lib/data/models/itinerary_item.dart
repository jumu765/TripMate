enum ActivityType {
  transport('Transport'),
  stay('Stay'),
  food('Food'),
  sightseeing('Sightseeing'),
  activity('Activity'),
  other('Other');

  const ActivityType(this.label);
  final String label;
}

/// One entry in a trip's day-wise schedule. Mirrors `itinerary_items`.
class ItineraryItem {
  const ItineraryItem({
    required this.id,
    required this.tripId,
    required this.title,
    required this.location,
    required this.startsAt,
    required this.type,
    required this.createdBy,
    this.endsAt,
    this.notes = '',
    this.estimatedCostCents = 0,
  });

  final String id;
  final String tripId;
  final String title;
  final String location;
  final DateTime startsAt;
  final DateTime? endsAt;
  final String notes;
  final int estimatedCostCents;
  final ActivityType type;
  final String createdBy;

  ItineraryItem copyWith({
    String? title,
    String? location,
    DateTime? startsAt,
    DateTime? endsAt,
    bool clearEndsAt = false,
    String? notes,
    int? estimatedCostCents,
    ActivityType? type,
  }) {
    return ItineraryItem(
      id: id,
      tripId: tripId,
      title: title ?? this.title,
      location: location ?? this.location,
      startsAt: startsAt ?? this.startsAt,
      endsAt: clearEndsAt ? null : (endsAt ?? this.endsAt),
      notes: notes ?? this.notes,
      estimatedCostCents: estimatedCostCents ?? this.estimatedCostCents,
      type: type ?? this.type,
      createdBy: createdBy,
    );
  }
}
