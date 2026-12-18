enum TripRole {
  owner('Owner'),
  admin('Admin'),
  member('Member');

  const TripRole(this.label);
  final String label;

  bool get canManageMembers => this == owner || this == admin;
  bool get canEditTrip => this == owner || this == admin;
  bool get canDeleteTrip => this == owner;
}

enum MembershipStatus {
  /// A confirmed member of the trip.
  active('Active'),

  /// Invited by an owner/admin, waiting for the user to respond.
  invited('Invited'),

  /// The user asked to join, waiting for an owner/admin to approve.
  requested('Requested'),

  /// Invitation or request was declined/rejected.
  declined('Declined');

  const MembershipStatus(this.label);
  final String label;
}

/// A user's relationship to a trip. Combines the planned `trip_members`,
/// `join_requests` and `trip_invitations` tables into one view model.
class TripMember {
  const TripMember({
    required this.id,
    required this.tripId,
    required this.userId,
    required this.role,
    required this.status,
    required this.createdAt,
    this.joinedAt,
    this.invitedBy,
    this.message = '',
  });

  final String id;
  final String tripId;
  final String userId;
  final TripRole role;
  final MembershipStatus status;
  final DateTime createdAt;
  final DateTime? joinedAt;
  final String? invitedBy;

  /// Optional note sent with a join request or invitation.
  final String message;

  bool get isActive => status == MembershipStatus.active;

  TripMember copyWith({
    TripRole? role,
    MembershipStatus? status,
    DateTime? joinedAt,
  }) {
    return TripMember(
      id: id,
      tripId: tripId,
      userId: userId,
      role: role ?? this.role,
      status: status ?? this.status,
      createdAt: createdAt,
      joinedAt: joinedAt ?? this.joinedAt,
      invitedBy: invitedBy,
      message: message,
    );
  }
}
