// DEMO MODE: every operation changes the in-memory sample data only.
// Nothing is sent anywhere. The app shows a "Demo data" banner in this mode.

import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/config/app_config.dart';
import '../../core/logic/booking_rules.dart';
import '../models/app_user.dart';
import '../models/booking.dart';
import '../models/chat_message.dart';
import '../models/expense.dart';
import '../models/itinerary_item.dart';
import '../models/settlement.dart';
import '../models/trip.dart';
import '../models/trip_member.dart';
import '../repositories/activity_feed.dart';
import '../repositories/repositories.dart';
import '../repositories/selectors.dart';
import 'backend.dart';

class MockBackend implements TripMateBackend {
  MockBackend(this._ref);

  final Ref _ref;

  String get _me => _ref.read(currentUserIdProvider);

  @override
  DataMode get mode => DataMode.mock;

  @override
  Future<void> refresh() => mockLatency(500);

  @override
  void clear() {}

  // ------------------------------------------------------------ Profile --

  @override
  Future<void> updateProfile(AppUser user) async {
    await mockLatency();
    _ref.read(usersProvider.notifier).update(user);
  }

  @override
  Future<void> updateNotificationPrefs(Map<String, bool> prefs) async {}

  // -------------------------------------------------------------- Trips --

  @override
  Future<String> createTrip({
    required String title,
    required String destination,
    required String description,
    required DateTime startDate,
    required DateTime endDate,
    required int budgetCents,
    required TripVisibility visibility,
    required TripCategory category,
    required int coverStyle,
    String? coverImagePath,
    int? maxMembers,
  }) async {
    await mockLatency();
    final trips = _ref.read(tripsProvider.notifier);
    final trip = trips.create(
      ownerId: _me,
      title: title,
      destination: destination,
      description: description,
      startDate: startDate,
      endDate: endDate,
      budgetCents: budgetCents,
      visibility: visibility,
      category: category,
      coverStyle: coverStyle,
      coverImagePath: coverImagePath,
    );
    if (maxMembers != null) {
      trips.update(trip.copyWith(maxMembers: maxMembers));
    }
    return trip.id;
  }

  @override
  Future<void> updateTrip(Trip trip) async {
    await mockLatency();
    _ref.read(tripsProvider.notifier).update(trip);
  }

  @override
  Future<void> setTripArchived(String tripId, bool archived) async {
    await mockLatency(400);
    _ref.read(tripsProvider.notifier).setArchived(tripId, archived);
  }

  @override
  Future<void> setTripCancelled(String tripId, bool cancelled) async {
    await mockLatency(400);
    _ref.read(tripsProvider.notifier).setCancelled(tripId, cancelled);
  }

  @override
  Future<void> deleteTrip(String tripId) async {
    await mockLatency(400);
    _ref.read(tripsProvider.notifier).delete(tripId);
  }

  @override
  Future<void> leaveTrip(String tripId) async {
    await mockLatency(400);
    final mine = _ref.read(myMembershipProvider(tripId));
    if (mine == null) return;
    if (mine.role == TripRole.owner) {
      throw const BackendFailure(
        'Transfer ownership to another member before leaving the trip.',
      );
    }
    _ref.read(membersProvider.notifier).remove(mine.id);
  }

  // ------------------------------------------------------------ Members --

  @override
  Future<void> inviteMember({
    required String tripId,
    required String email,
    TripRole role = TripRole.member,
    String message = '',
  }) async {
    await mockLatency();
    final wanted = email.trim().toLowerCase();
    AppUser? user;
    for (final u in _ref.read(usersProvider)) {
      if (u.email.toLowerCase() == wanted) user = u;
    }
    if (user == null) {
      throw const BackendFailure(
        'Demo mode can only invite the sample users. Connect Supabase to '
        'invite anyone by email.',
      );
    }
    final error = _ref
        .read(membersProvider.notifier)
        .invite(
          tripId: tripId,
          userId: user.id,
          invitedBy: _me,
          role: role,
          message: message,
        );
    if (error != null) throw BackendFailure(error);
    notifyMemberInvited(_ref, tripId, user.id);
  }

  @override
  Future<void> respondToInvitation(
    TripMember invitation, {
    required bool accept,
  }) async {
    await mockLatency();
    final members = _ref.read(membersProvider.notifier);
    accept ? members.approve(invitation.id) : members.decline(invitation.id);
  }

  @override
  Future<void> revokeInvitation(TripMember invitation) async {
    await mockLatency(400);
    _ref.read(membersProvider.notifier).remove(invitation.id);
  }

  @override
  Future<void> requestToJoin(String tripId, String message) async {
    await mockLatency();
    final error = _ref
        .read(membersProvider.notifier)
        .requestToJoin(tripId, _me, message);
    if (error != null) throw BackendFailure(error);
  }

  @override
  Future<void> cancelJoinRequest(TripMember request) async {
    await mockLatency(400);
    _ref.read(membersProvider.notifier).cancelRequest(request.id);
  }

  @override
  Future<void> reviewJoinRequest(
    TripMember request, {
    required bool approve,
  }) async {
    await mockLatency();
    final members = _ref.read(membersProvider.notifier);
    approve ? members.approve(request.id) : members.decline(request.id);
  }

  // ---------------------------------------------- Audience (Custom tours) --

  int _seats(String tripId) => seatsTaken(
    tripId: tripId,
    members: _ref.read(membersProvider),
    bookings: _ref.read(bookingsProvider),
  );

  /// A confirmed booking ended: its person leaves the trip (not the owner).
  void _endMembership(TourBooking booking) {
    for (final m in _ref.read(membersProvider)) {
      if (m.tripId == booking.tripId &&
          m.userId == booking.userId &&
          m.isActive &&
          m.role != TripRole.owner) {
        _ref.read(membersProvider.notifier).remove(m.id);
      }
    }
  }

  bool _manages(String tripId) =>
      _ref.read(myRoleProvider(tripId))?.canManageMembers ?? false;

  /// Same rule as private.can_view_trip() in the database.
  bool _canView(Trip trip) {
    if (trip.visibility == TripVisibility.public) return true;
    if (_ref.read(myMembershipProvider(trip.id)) != null) return true;
    if (_ref.read(myOpenBookingProvider(trip.id)) != null) return true;
    return trip.visibility == TripVisibility.custom &&
        _ref
            .read(audienceProvider)
            .any((a) => a.tripId == trip.id && a.userId == _me);
  }

  @override
  Future<void> addAudience(String tripId, String email) async {
    await mockLatency(400);
    if (!_manages(tripId)) {
      throw const BackendFailure(
        'Only the tour owner or an admin can choose who sees this tour.',
      );
    }
    final wanted = email.trim().toLowerCase();
    if (BookingRules.email(wanted) != null) {
      throw const BackendFailure('Enter a valid email address.');
    }
    String? userId;
    for (final u in _ref.read(usersProvider)) {
      if (u.email.toLowerCase() == wanted) userId = u.id;
    }
    if (userId == _me) {
      throw const BackendFailure('You can already see this tour.');
    }
    final existing = _ref.read(tripAudienceProvider(tripId));
    if (existing.any((a) => a.email.toLowerCase() == wanted)) {
      throw const BackendFailure('This person can already see this tour.');
    }
    _ref
        .read(audienceProvider.notifier)
        .add(
          AudienceEntry(
            id: 'a${DateTime.now().microsecondsSinceEpoch}',
            tripId: tripId,
            email: wanted,
            userId: userId,
            createdAt: DateTime.now(),
          ),
        );
  }

  @override
  Future<void> removeAudience(AudienceEntry entry) async {
    await mockLatency(300);
    if (!_manages(entry.tripId)) throw const BackendFailure('Not found.');
    _ref.read(audienceProvider.notifier).remove(entry.id);
  }

  // ----------------------------------------------------------- Bookings --

  @override
  Future<TourBooking> submitBooking(BookingRequest r) async {
    await mockLatency();
    for (final b in _ref.read(bookingsProvider)) {
      if (b.id == 'b-${r.clientToken}') return b; // retried submission
    }
    final trip = _ref.read(tripByIdProvider(r.tripId));
    if (trip == null || !_canView(trip)) {
      throw const BackendFailure('Tour not found.');
    }
    final eligibility = bookingEligibility(
      trip: trip,
      userId: _me,
      isActiveMember: _ref.read(myRoleProvider(trip.id)) != null,
      openBooking: _ref.read(myOpenBookingProvider(trip.id)),
    );
    if (eligibility != BookingEligibility.allowed) {
      throw BackendFailure(eligibility.message);
    }
    final problem =
        BookingRules.name(r.fullName) ??
        BookingRules.phone(r.phone) ??
        BookingRules.email(r.email) ??
        BookingRules.participants('${r.participants}') ??
        BookingRules.date(r.preferredDate, trip) ??
        BookingRules.message(r.message) ??
        placesProblem(
          maxMembers: trip.maxMembers,
          taken: _seats(trip.id),
          participants: r.participants,
        );
    if (problem != null) throw BackendFailure(problem);

    final booking = TourBooking(
      id: 'b-${r.clientToken}',
      tripId: r.tripId,
      userId: _me,
      fullName: r.fullName.trim(),
      phone: BookingRules.normalizePhone(r.phone)!,
      email: r.email.trim().toLowerCase(),
      participants: r.participants,
      preferredDate: r.preferredDate,
      message: r.message.trim(),
      status: BookingStatus.pending,
      createdAt: DateTime.now(),
    );
    _ref.read(bookingsProvider.notifier).add(booking);
    return booking;
  }

  @override
  Future<void> cancelBooking(TourBooking booking) async {
    await mockLatency(400);
    if (booking.userId != _me) throw const BackendFailure('Booking not found.');
    if (!booking.isOpen) {
      throw const BackendFailure('This booking can no longer be cancelled.');
    }
    if (booking.status == BookingStatus.confirmed) _endMembership(booking);
    _ref
        .read(bookingsProvider.notifier)
        .update(booking.copyWith(status: BookingStatus.cancelled));
  }

  @override
  Future<void> reviewBooking(
    TourBooking booking,
    BookingStatus status, {
    String note = '',
  }) async {
    await mockLatency(400);
    if (!_manages(booking.tripId)) {
      throw const BackendFailure('Booking not found.');
    }
    final allowed =
        (booking.status == BookingStatus.pending &&
            (status == BookingStatus.confirmed ||
                status == BookingStatus.rejected)) ||
        (booking.status == BookingStatus.confirmed &&
            status == BookingStatus.cancelled);
    if (!allowed) {
      throw BackendFailure(
        'A ${booking.status.label.toLowerCase()} booking cannot be changed '
        'to ${status.label.toLowerCase()}.',
      );
    }
    if (status == BookingStatus.confirmed) {
      // As in the database: check the places, then add the person.
      final trip = _ref.read(tripByIdProvider(booking.tripId))!;
      final left = trip.maxMembers - _seats(trip.id);
      if (booking.participants > left) {
        throw BackendFailure(
          'Not enough places left: this booking needs '
          '${booking.participants}, and ${left < 0 ? 0 : left} '
          '${left == 1 ? 'is' : 'are'} left',
        );
      }
      _ref
          .read(membersProvider.notifier)
          .addActive(booking.tripId, booking.userId);
    } else if (status == BookingStatus.cancelled) {
      _endMembership(booking);
    }
    _ref
        .read(bookingsProvider.notifier)
        .update(
          booking.copyWith(
            status: status,
            responseNote: note.trim(),
            reviewedAt: DateTime.now(),
          ),
        );
  }

  @override
  Future<void> changeMemberRole(TripMember member, TripRole role) async {
    await mockLatency(400);
    _ref.read(membersProvider.notifier).changeRole(member.id, role);
  }

  @override
  Future<void> removeMember(TripMember member) async {
    await mockLatency(400);
    _ref.read(membersProvider.notifier).remove(member.id);
  }

  // ---------------------------------------------------------- Itinerary --

  @override
  Future<String> addActivity({
    required String tripId,
    required String title,
    required String location,
    required DateTime startsAt,
    DateTime? endsAt,
    required ActivityType type,
    String notes = '',
    int estimatedCostCents = 0,
  }) async {
    await mockLatency();
    final item = _ref
        .read(itineraryProvider.notifier)
        .add(
          tripId: tripId,
          title: title,
          location: location,
          startsAt: startsAt,
          endsAt: endsAt,
          type: type,
          createdBy: _me,
          notes: notes,
          estimatedCostCents: estimatedCostCents,
        );
    notifyItineraryAdded(_ref, item);
    return item.id;
  }

  @override
  Future<void> updateActivity(ItineraryItem item) async {
    await mockLatency();
    _ref.read(itineraryProvider.notifier).update(item);
  }

  @override
  Future<void> deleteActivity(String id) async {
    await mockLatency(400);
    _ref.read(itineraryProvider.notifier).delete(id);
  }

  // ----------------------------------------------------------- Expenses --

  @override
  Future<String> createExpense({
    required String tripId,
    required String title,
    required int amountCents,
    required ExpenseCategory category,
    required String paidBy,
    required DateTime date,
    required SplitMethod splitMethod,
    required Map<String, int> shares,
    Map<String, double> percents = const {},
    String notes = '',
    String? receiptPath,
  }) async {
    await mockLatency();
    final expense = _ref
        .read(expensesProvider.notifier)
        .add(
          tripId: tripId,
          title: title,
          amountCents: amountCents,
          category: category,
          paidBy: paidBy,
          date: date,
          splitMethod: splitMethod,
          shares: shares,
          createdBy: _me,
          notes: notes,
          receiptPath: receiptPath,
        );
    notifyExpenseAdded(_ref, expense);
    return expense.id;
  }

  @override
  Future<void> updateExpense(
    Expense expense, {
    Map<String, double> percents = const {},
  }) async {
    await mockLatency();
    _ref.read(expensesProvider.notifier).update(expense);
  }

  @override
  Future<void> deleteExpense(String id) async {
    await mockLatency(400);
    _ref.read(expensesProvider.notifier).delete(id);
  }

  // -------------------------------------------------------- Settlements --

  @override
  Future<String> recordSettlement({
    required String tripId,
    required String fromUserId,
    required String toUserId,
    required int amountCents,
    required String method,
    String note = '',
  }) async {
    await mockLatency();
    final s = _ref
        .read(settlementsProvider.notifier)
        .record(
          tripId: tripId,
          fromUserId: fromUserId,
          toUserId: toUserId,
          amountCents: amountCents,
          recordedBy: _me,
          method: method,
          note: note,
        );
    notifySettlementRecorded(_ref, s);
    return s.id;
  }

  @override
  Future<void> respondToSettlement(String id, {required bool confirm}) async {
    await mockLatency();
    _ref
        .read(settlementsProvider.notifier)
        .setStatus(
          id,
          confirm ? SettlementStatus.confirmed : SettlementStatus.rejected,
        );
  }

  // ------------------------------------------------------ Notifications --

  @override
  Future<void> markNotificationRead(String id, {bool read = true}) async =>
      _ref.read(notificationsProvider.notifier).markRead(id, read);

  @override
  Future<void> markAllNotificationsRead() async =>
      _ref.read(notificationsProvider.notifier).markAllRead();

  @override
  Future<void> deleteNotification(String id) async =>
      _ref.read(notificationsProvider.notifier).delete(id);

  @override
  Future<void> clearNotifications() async =>
      _ref.read(notificationsProvider.notifier).clearAll();

  // --------------------------------------------------------- Group chat --
  // Demo mode: messages stay in memory on this device; nobody else
  // receives them.

  void _requireMember(String tripId) {
    if (_ref.read(myRoleProvider(tripId)) == null) {
      throw const BackendFailure('Trip not found.');
    }
  }

  @override
  Future<void> loadMessages(String tripId) async {
    await mockLatency(300);
    _requireMember(tripId);
  }

  @override
  Future<void> sendMessage(String tripId, String body) async {
    final text = body.trim();
    _requireMember(tripId);
    if (text.isEmpty) throw const BackendFailure('Type a message first.');
    if (text.length > 2000) {
      throw const BackendFailure('A message can be at most 2000 characters.');
    }
    await mockLatency(200);
    _ref
        .read(chatMessagesProvider.notifier)
        .upsert(
          ChatMessage(
            id: 'msg${DateTime.now().microsecondsSinceEpoch}',
            tripId: tripId,
            senderId: _me,
            body: text,
            createdAt: DateTime.now(),
          ),
        );
  }

  @override
  Future<void> markChatRead(String tripId) async =>
      _ref.read(chatUnreadProvider.notifier).markRead(tripId);

  @override
  void Function() watchMessages(String tripId) => () {};
}
