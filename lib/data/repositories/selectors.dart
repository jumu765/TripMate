// Derived, read-only views over the repositories. Screens watch these so
// they rebuild automatically when the underlying data changes.

import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/config/app_config.dart';
import '../../core/logic/balance_calculator.dart';
import '../../features/auth/auth_controller.dart';
import '../models/app_user.dart';
import '../../core/logic/booking_rules.dart';
import '../models/booking.dart';
import '../models/chat_message.dart';
import '../models/expense.dart';
import '../models/itinerary_item.dart';
import '../models/settlement.dart';
import '../models/trip.dart';
import '../models/trip_member.dart';
import 'repositories.dart';

/// The signed-in user's id, or empty for a guest (signed out). Empty
/// matches no records, so guests never see anyone's personal data, in demo
/// mode as well as with the backend.
final currentUserIdProvider = Provider<String>(
  (ref) => ref.watch(authProvider).userId ?? '',
);

/// True while browsing without an account.
final isGuestProvider = Provider<bool>(
  (ref) => !ref.watch(authProvider.select((a) => a.isSignedIn)),
);

final currentUserProvider = Provider<AppUser>((ref) {
  final id = ref.watch(currentUserIdProvider);
  for (final u in ref.watch(usersProvider)) {
    if (u.id == id) return u;
  }
  // Backend mode, before the profile has loaded: a placeholder built from
  // the auth session so screens can still render.
  final auth = ref.watch(authProvider);
  return AppUser(
    id: id,
    name: auth.displayName ?? '',
    email: auth.email ?? '',
    country: '',
    joinedAt: DateTime.now(),
  );
});

final userByIdProvider = Provider.family<AppUser?, String>((ref, id) {
  for (final u in ref.watch(usersProvider)) {
    if (u.id == id) return u;
  }
  return null;
});

final tripByIdProvider = Provider.family<Trip?, String>((ref, id) {
  for (final t in ref.watch(tripsProvider)) {
    if (t.id == id) return t;
  }
  return null;
});

/// All membership records (any status) for a trip.
final tripMembershipsProvider = Provider.family<List<TripMember>, String>(
  (ref, tripId) =>
      ref.watch(membersProvider).where((m) => m.tripId == tripId).toList(),
);

/// Active members of a trip, owner first, then admins, then members.
final activeMembersProvider = Provider.family<List<TripMember>, String>((
  ref,
  tripId,
) {
  final list = ref
      .watch(tripMembershipsProvider(tripId))
      .where((m) => m.isActive)
      .toList();
  list.sort((a, b) => a.role.index.compareTo(b.role.index));
  return list;
});

/// Number of active members. For trips whose member list the user cannot
/// see (public trips in Explore), the count reported by the server.
final tripMemberCountProvider = Provider.family<int, String>((ref, tripId) {
  final visible = ref.watch(activeMembersProvider(tripId)).length;
  if (visible > 0) return visible;
  return ref.watch(tripByIdProvider(tripId))?.memberCountHint ?? 0;
});

/// The current user's membership record for a trip, if any.
final myMembershipProvider = Provider.family<TripMember?, String>((
  ref,
  tripId,
) {
  final me = ref.watch(currentUserIdProvider);
  for (final m in ref.watch(tripMembershipsProvider(tripId))) {
    if (m.userId == me) return m;
  }
  return null;
});

/// The current user's role in a trip, or null if not an active member.
final myRoleProvider = Provider.family<TripRole?, String>((ref, tripId) {
  final m = ref.watch(myMembershipProvider(tripId));
  return (m != null && m.isActive) ? m.role : null;
});

/// Trips the current user is an active member of (not archived).
final myTripsProvider = Provider<List<Trip>>((ref) {
  final me = ref.watch(currentUserIdProvider);
  final ids = ref
      .watch(membersProvider)
      .where((m) => m.userId == me && m.isActive)
      .map((m) => m.tripId)
      .toSet();
  final trips = ref
      .watch(tripsProvider)
      .where((t) => ids.contains(t.id))
      .toList();
  trips.sort((a, b) => a.startDate.compareTo(b.startDate));
  return trips;
});

/// Public trips the current user has not joined — the Explore feed.
final exploreTripsProvider = Provider<List<Trip>>((ref) {
  final me = ref.watch(currentUserIdProvider);
  final mine = ref
      .watch(membersProvider)
      .where((m) => m.userId == me && m.isActive)
      .map((m) => m.tripId)
      .toSet();
  return ref
      .watch(tripsProvider)
      .where(
        (t) =>
            t.visibility == TripVisibility.public &&
            !t.isArchived &&
            !mine.contains(t.id) &&
            (t.status == TripStatus.upcoming || t.status == TripStatus.ongoing),
      )
      .toList()
    ..sort((a, b) => a.startDate.compareTo(b.startDate));
});

/// Whether the current user may open a tour's details. In backend mode
/// the server only returns tours the user may see (RLS), so anything in the
/// cache is allowed; demo mode applies the same rules on the device.
final canViewTripProvider = Provider.family<bool, String>((ref, tripId) {
  final trip = ref.watch(tripByIdProvider(tripId));
  if (trip == null) return false;
  if (ref.watch(dataModeProvider) == DataMode.supabase) return true;
  if (trip.visibility == TripVisibility.public) return true;
  if (ref.watch(myMembershipProvider(tripId)) != null) return true;
  if (ref.watch(myOpenBookingProvider(tripId)) != null) return true;
  final me = ref.watch(currentUserIdProvider);
  return trip.visibility == TripVisibility.custom &&
      ref
          .watch(audienceProvider)
          .any((a) => a.tripId == tripId && a.userId == me);
});

/// Custom tours other people shared with the current user (not joined).
final sharedWithMeTripsProvider = Provider<List<Trip>>((ref) {
  final me = ref.watch(currentUserIdProvider);
  final mine = ref
      .watch(membersProvider)
      .where((m) => m.userId == me && m.isActive)
      .map((m) => m.tripId)
      .toSet();
  final shared = ref
      .watch(audienceProvider)
      .where((a) => a.userId == me)
      .map((a) => a.tripId)
      .toSet();
  return ref
      .watch(tripsProvider)
      .where(
        (t) =>
            t.visibility == TripVisibility.custom &&
            shared.contains(t.id) &&
            !mine.contains(t.id) &&
            !t.isArchived &&
            !t.isCancelled,
      )
      .toList()
    ..sort((a, b) => a.startDate.compareTo(b.startDate));
});

/// People selected to see a Custom tour (visible to its owner/admins).
final tripAudienceProvider = Provider.family<List<AudienceEntry>, String>(
  (ref, tripId) =>
      ref.watch(audienceProvider).where((a) => a.tripId == tripId).toList()
        ..sort((a, b) => a.email.compareTo(b.email)),
);

/// The current user's bookings, newest first (their booking history).
final myBookingsProvider = Provider<List<TourBooking>>((ref) {
  final me = ref.watch(currentUserIdProvider);
  return ref.watch(bookingsProvider).where((b) => b.userId == me).toList()
    ..sort((a, b) => b.createdAt.compareTo(a.createdAt));
});

/// The current user's open (pending or confirmed) booking for a tour.
final myOpenBookingProvider = Provider.family<TourBooking?, String>((
  ref,
  tripId,
) {
  for (final b in ref.watch(myBookingsProvider)) {
    if (b.tripId == tripId && b.isOpen) return b;
  }
  return null;
});

/// Bookings for a tour, for its owner/admins: pending first, then newest.
final tripBookingsProvider = Provider.family<List<TourBooking>, String>((
  ref,
  tripId,
) {
  final me = ref.watch(currentUserIdProvider);
  final role = ref.watch(myRoleProvider(tripId));
  if (role == null || !role.canManageMembers) return const [];
  return ref
      .watch(bookingsProvider)
      .where((b) => b.tripId == tripId && b.userId != me)
      .toList()
    ..sort((a, b) {
      final p = (a.status == BookingStatus.pending ? 0 : 1).compareTo(
        b.status == BookingStatus.pending ? 0 : 1,
      );
      return p != 0 ? p : b.createdAt.compareTo(a.createdAt);
    });
});

/// Pending booking requests across every tour the user manages.
final pendingBookingsToReviewProvider = Provider<int>((ref) {
  final me = ref.watch(currentUserIdProvider);
  final members = ref.watch(membersProvider);
  final managed = members
      .where((m) => m.userId == me && m.isActive && m.role.canManageMembers)
      .map((m) => m.tripId)
      .toSet();
  return ref
      .watch(bookingsProvider)
      .where(
        (b) =>
            managed.contains(b.tripId) &&
            b.userId != me &&
            b.status == BookingStatus.pending,
      )
      .length;
});

/// Invitations waiting for the current user's response.
final myInvitationsProvider = Provider<List<TripMember>>((ref) {
  final me = ref.watch(currentUserIdProvider);
  return ref
      .watch(membersProvider)
      .where((m) => m.userId == me && m.status == MembershipStatus.invited)
      .toList();
});

/// Join requests the current user can approve (trips where they are
/// owner or admin).
final requestsToReviewProvider = Provider<List<TripMember>>((ref) {
  final me = ref.watch(currentUserIdProvider);
  final members = ref.watch(membersProvider);
  final managed = members
      .where((m) => m.userId == me && m.isActive && m.role.canManageMembers)
      .map((m) => m.tripId)
      .toSet();
  return members
      .where(
        (m) =>
            managed.contains(m.tripId) &&
            m.status == MembershipStatus.requested,
      )
      .toList();
});

final tripItineraryProvider = Provider.family<List<ItineraryItem>, String>((
  ref,
  tripId,
) {
  final list = ref
      .watch(itineraryProvider)
      .where((i) => i.tripId == tripId)
      .toList();
  list.sort((a, b) => a.startsAt.compareTo(b.startsAt));
  return list;
});

final itineraryItemProvider = Provider.family<ItineraryItem?, String>((
  ref,
  id,
) {
  for (final i in ref.watch(itineraryProvider)) {
    if (i.id == id) return i;
  }
  return null;
});

final tripExpensesProvider = Provider.family<List<Expense>, String>((
  ref,
  tripId,
) {
  final list = ref
      .watch(expensesProvider)
      .where((e) => e.tripId == tripId)
      .toList();
  list.sort((a, b) => b.date.compareTo(a.date));
  return list;
});

final expenseByIdProvider = Provider.family<Expense?, String>((ref, id) {
  for (final e in ref.watch(expensesProvider)) {
    if (e.id == id) return e;
  }
  return null;
});

final tripSettlementsProvider = Provider.family<List<Settlement>, String>((
  ref,
  tripId,
) {
  final list = ref
      .watch(settlementsProvider)
      .where((s) => s.tripId == tripId)
      .toList();
  list.sort((a, b) => b.recordedAt.compareTo(a.recordedAt));
  return list;
});

final settlementByIdProvider = Provider.family<Settlement?, String>((ref, id) {
  for (final s in ref.watch(settlementsProvider)) {
    if (s.id == id) return s;
  }
  return null;
});

/// Balances for every active member of a trip.
///
/// Backend mode uses the balances calculated by the database
/// (`trip_member_balances`), so money shown to the user never depends on
/// the device's arithmetic alone. Demo mode calculates them locally.
final tripBalancesProvider = Provider.family<List<MemberBalance>, String>((
  ref,
  tripId,
) {
  final server = ref.watch(serverBalancesProvider)[tripId];
  if (server != null) {
    return [...server]..sort((a, b) => b.netCents.compareTo(a.netCents));
  }
  final balances = BalanceCalculator.balances(
    memberIds: ref
        .watch(activeMembersProvider(tripId))
        .map((m) => m.userId)
        .toList(),
    expenses: ref.watch(tripExpensesProvider(tripId)),
    settlements: ref.watch(tripSettlementsProvider(tripId)),
  );
  balances.sort((a, b) => b.netCents.compareTo(a.netCents));
  return balances;
});

final tripSuggestionsProvider =
    Provider.family<List<SettlementSuggestion>, String>(
      (ref, tripId) =>
          BalanceCalculator.suggest(ref.watch(tripBalancesProvider(tripId))),
    );

/// The current user's net balance in one trip.
final myTripBalanceProvider = Provider.family<MemberBalance?, String>((
  ref,
  tripId,
) {
  final me = ref.watch(currentUserIdProvider);
  for (final b in ref.watch(tripBalancesProvider(tripId))) {
    if (b.userId == me) return b;
  }
  return null;
});

/// Expenses from every trip the current user belongs to, newest first.
final myExpensesProvider = Provider<List<Expense>>((ref) {
  final tripIds = ref.watch(myTripsProvider).map((t) => t.id).toSet();
  return ref
      .watch(expensesProvider)
      .where((e) => tripIds.contains(e.tripId))
      .toList()
    ..sort((a, b) => b.date.compareTo(a.date));
});

/// Totals across all of the current user's trips.
class MoneySummary {
  const MoneySummary({
    required this.totalSpentCents,
    required this.myPaidCents,
    required this.myShareCents,
    required this.owedToMeCents,
    required this.iOweCents,
    required this.settledCents,
    required this.pendingSettlements,
  });

  final int totalSpentCents;
  final int myPaidCents;
  final int myShareCents;
  final int owedToMeCents;
  final int iOweCents;
  final int settledCents;
  final int pendingSettlements;

  int get netCents => owedToMeCents - iOweCents;
}

final myMoneySummaryProvider = Provider<MoneySummary>((ref) {
  final me = ref.watch(currentUserIdProvider);
  final trips = ref.watch(myTripsProvider);
  var total = 0, paid = 0, share = 0, owed = 0, owe = 0, settled = 0;
  for (final t in trips) {
    for (final e in ref.watch(tripExpensesProvider(t.id))) {
      total += e.amountCents;
      if (e.paidBy == me) paid += e.amountCents;
      share += e.shareOf(me);
    }
    final b = ref.watch(myTripBalanceProvider(t.id));
    if (b != null) {
      if (b.netCents > 0) owed += b.netCents;
      if (b.netCents < 0) owe += -b.netCents;
      settled += b.sentCents + b.receivedCents;
    }
  }
  final tripIds = trips.map((t) => t.id).toSet();
  final pending = ref
      .watch(settlementsProvider)
      .where(
        (s) =>
            tripIds.contains(s.tripId) &&
            s.status == SettlementStatus.pending &&
            (s.fromUserId == me || s.toUserId == me),
      )
      .length;
  return MoneySummary(
    totalSpentCents: total,
    myPaidCents: paid,
    myShareCents: share,
    owedToMeCents: owed,
    iOweCents: owe,
    settledCents: settled,
    pendingSettlements: pending,
  );
});

final unreadNotificationCountProvider = Provider<int>(
  (ref) => ref.watch(isGuestProvider)
      ? 0 // guests have no notifications
      : ref.watch(notificationsProvider).where((n) => !n.isRead).length,
);

// ------------------------------------------------------------ Group chat ----

/// A trip's chat messages, oldest first. Empty unless the user is an active
/// member (the database returns nothing to anyone else).
final tripMessagesProvider = Provider.family<List<ChatMessage>, String>((
  ref,
  tripId,
) {
  if (ref.watch(myRoleProvider(tripId)) == null) return const [];
  return ref
      .watch(chatMessagesProvider)
      .where((m) => m.tripId == tripId)
      .toList()
    ..sort((a, b) => a.createdAt.compareTo(b.createdAt));
});

/// Unread chat messages for one trip (0 when not an active member).
final tripChatUnreadProvider = Provider.family<int, String>((ref, tripId) {
  if (ref.watch(myRoleProvider(tripId)) == null) return 0;
  return ref.watch(chatUnreadProvider)[tripId] ?? 0;
});

/// Places taken and left on a trip, counted like the database.
final tripPlacesProvider = Provider.family<({int taken, int left}), String>((
  ref,
  tripId,
) {
  final trip = ref.watch(tripByIdProvider(tripId));
  final members = ref.watch(membersProvider);
  final taken = seatsTaken(
    tripId: tripId,
    members: members,
    bookings: ref.watch(bookingsProvider),
  );
  // A guest or non-member sees the server's member count only.
  final count = members.any((m) => m.tripId == tripId && m.isActive)
      ? taken
      : (trip?.memberCountHint ?? taken);
  final max = trip?.maxMembers ?? 0;
  return (taken: count, left: (max - count).clamp(0, max));
});
