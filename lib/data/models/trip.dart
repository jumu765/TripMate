import '../../core/utils/formatters.dart';

enum TripStatus {
  upcoming('Upcoming'),
  ongoing('Ongoing'),
  completed('Completed'),
  cancelled('Cancelled');

  const TripStatus(this.label);
  final String label;
}

/// Who can see a trip (tour). Enforced by the database (RLS), not only here.
enum TripVisibility {
  public(
    'Public',
    'Anyone signed in can find it in Explore, open it and book it',
  ),
  private(
    'Private',
    'Hidden from Explore. Only you, members and people you invite can see it',
  ),
  custom(
    'Custom',
    'Hidden from Explore. Only you, members and the people you choose',
  );

  const TripVisibility(this.label, this.description);
  final String label;
  final String description;
}

enum TripCategory {
  beach('Beach'),
  mountain('Mountain'),
  forest('Nature'),
  city('City'),
  cultural('Culture'),
  adventure('Adventure');

  const TripCategory(this.label);
  final String label;
}

/// A trip. Mirrors the planned `trips` table.
class Trip {
  const Trip({
    required this.id,
    required this.title,
    required this.destination,
    required this.description,
    required this.ownerId,
    required this.startDate,
    required this.endDate,
    required this.budgetCents,
    required this.visibility,
    required this.category,
    required this.createdAt,
    this.coverStyle = 0,
    this.coverImagePath,
    this.isCancelled = false,
    this.isArchived = false,
    this.maxMembers = 12,
    this.memberCountHint,
    this.memberCanAddExpenses = true,
    this.memberCanEditOwnExpenses = true,
    this.memberCanAddItinerary = true,
    this.memberCanInvite = false,
  });

  final String id;
  final String title;
  final String destination;
  final String description;
  final String ownerId;
  final DateTime startDate;
  final DateTime endDate;

  /// Estimated total budget for the group, in paisa.
  final int budgetCents;
  final TripVisibility visibility;
  final TripCategory category;
  final DateTime createdAt;

  /// Index into `AppColors.coverGradients` when no photo is set.
  final int coverStyle;

  /// The cover photo: a local file path or a signed `https` URL.
  final String? coverImagePath;
  final bool isCancelled;
  final bool isArchived;
  final int maxMembers;

  /// Active member count reported by the server for trips whose member
  /// list the user cannot see (Explore results).
  final int? memberCountHint;

  // Member permissions set by the owner. Enforced by the database.
  final bool memberCanAddExpenses;
  final bool memberCanEditOwnExpenses;
  final bool memberCanAddItinerary;
  final bool memberCanInvite;

  /// Status is derived from the dates unless the trip was cancelled.
  TripStatus get status {
    if (isCancelled) return TripStatus.cancelled;
    final today = Dates.today();
    if (today.isBefore(Dates.dateOnly(startDate))) return TripStatus.upcoming;
    if (today.isAfter(Dates.dateOnly(endDate))) return TripStatus.completed;
    return TripStatus.ongoing;
  }

  int get durationDays =>
      Dates.dateOnly(endDate).difference(Dates.dateOnly(startDate)).inDays + 1;

  /// 1-based day number of the trip for [date], or null if outside the trip.
  int? dayNumberOf(DateTime date) {
    final n = Dates.dateOnly(date).difference(Dates.dateOnly(startDate)).inDays;
    if (n < 0 || n >= durationDays) return null;
    return n + 1;
  }

  Trip copyWith({
    String? title,
    String? destination,
    String? description,
    DateTime? startDate,
    DateTime? endDate,
    int? budgetCents,
    TripVisibility? visibility,
    TripCategory? category,
    int? coverStyle,
    String? coverImagePath,
    bool clearCoverImage = false,
    bool? isCancelled,
    bool? isArchived,
    int? maxMembers,
    bool? memberCanAddExpenses,
    bool? memberCanEditOwnExpenses,
    bool? memberCanAddItinerary,
    bool? memberCanInvite,
  }) {
    return Trip(
      id: id,
      title: title ?? this.title,
      destination: destination ?? this.destination,
      description: description ?? this.description,
      ownerId: ownerId,
      startDate: startDate ?? this.startDate,
      endDate: endDate ?? this.endDate,
      budgetCents: budgetCents ?? this.budgetCents,
      visibility: visibility ?? this.visibility,
      category: category ?? this.category,
      createdAt: createdAt,
      coverStyle: coverStyle ?? this.coverStyle,
      coverImagePath: clearCoverImage
          ? null
          : (coverImagePath ?? this.coverImagePath),
      isCancelled: isCancelled ?? this.isCancelled,
      isArchived: isArchived ?? this.isArchived,
      maxMembers: maxMembers ?? this.maxMembers,
      memberCountHint: memberCountHint,
      memberCanAddExpenses: memberCanAddExpenses ?? this.memberCanAddExpenses,
      memberCanEditOwnExpenses:
          memberCanEditOwnExpenses ?? this.memberCanEditOwnExpenses,
      memberCanAddItinerary:
          memberCanAddItinerary ?? this.memberCanAddItinerary,
      memberCanInvite: memberCanInvite ?? this.memberCanInvite,
    );
  }
}
