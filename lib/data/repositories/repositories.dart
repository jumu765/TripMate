// The app's in-memory record store.
//
// Demo mode (DataMode.mock): each notifier is seeded from `mock_data.dart`
// and its methods change records in memory only. `MockBackend` calls them.
//
// Backend mode (DataMode.supabase): the notifiers start empty and act as a
// read cache. `SupabaseBackend` fills them with `replaceAll` after loading
// from Supabase, and again after every change, so screens can keep reading
// them synchronously through the selectors. Screens never call the mutating
// methods directly; they go through `backendProvider`.

import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/config/app_config.dart';
import '../../core/logic/balance_calculator.dart';
import '../mock/mock_data.dart';
import '../models/app_notification.dart';
import '../models/app_user.dart';
import '../models/booking.dart';
import '../models/chat_message.dart';
import '../models/expense.dart';
import '../models/itinerary_item.dart';
import '../models/settlement.dart';
import '../models/trip.dart';
import '../models/trip_member.dart';

/// Simulated network delay so loading states are visible in the demo.
Future<void> mockLatency([int ms = 650]) =>
    Future<void>.delayed(Duration(milliseconds: ms));

String _newId(String prefix) =>
    '$prefix${DateTime.now().microsecondsSinceEpoch}';

// ---------------------------------------------------------------- Users ----

final usersProvider = NotifierProvider<UsersNotifier, List<AppUser>>(
  UsersNotifier.new,
);

class UsersNotifier extends Notifier<List<AppUser>> {
  @override
  List<AppUser> build() =>
      ref.watch(dataModeProvider) == DataMode.mock ? mockUsers() : const [];

  /// Replaces every record (used by the backend sync).
  void replaceAll(List<AppUser> items) => state = items;

  void update(AppUser user) {
    state = [
      for (final u in state)
        if (u.id == user.id) user else u,
    ];
  }

  /// Adds [user], or replaces the record with the same id.
  void upsert(AppUser user) =>
      state = [...state.where((u) => u.id != user.id), user];
}

// ---------------------------------------------------------------- Trips ----

final tripsProvider = NotifierProvider<TripsNotifier, List<Trip>>(
  TripsNotifier.new,
);

class TripsNotifier extends Notifier<List<Trip>> {
  @override
  List<Trip> build() =>
      ref.watch(dataModeProvider) == DataMode.mock ? mockTrips() : const [];

  /// Replaces every record (used by the backend sync).
  void replaceAll(List<Trip> items) => state = items;

  /// Creates a trip and makes [ownerId] its owner.
  Trip create({
    required String ownerId,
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
  }) {
    final trip = Trip(
      id: _newId('t'),
      title: title,
      destination: destination,
      description: description,
      ownerId: ownerId,
      startDate: startDate,
      endDate: endDate,
      budgetCents: budgetCents,
      visibility: visibility,
      category: category,
      coverStyle: coverStyle,
      coverImagePath: coverImagePath,
      createdAt: DateTime.now(),
    );
    state = [trip, ...state];
    ref.read(membersProvider.notifier).addOwner(trip.id, ownerId);
    return trip;
  }

  void update(Trip trip) {
    state = [
      for (final t in state)
        if (t.id == trip.id) trip else t,
    ];
  }

  void setArchived(String tripId, bool archived) {
    final trip = state.firstWhere((t) => t.id == tripId);
    update(trip.copyWith(isArchived: archived));
  }

  void setCancelled(String tripId, bool cancelled) {
    final trip = state.firstWhere((t) => t.id == tripId);
    update(trip.copyWith(isCancelled: cancelled));
  }

  /// Deletes a trip and everything that belongs to it.
  void delete(String tripId) {
    state = state.where((t) => t.id != tripId).toList();
    ref.read(membersProvider.notifier).removeTrip(tripId);
    ref.read(itineraryProvider.notifier).removeTrip(tripId);
    ref.read(expensesProvider.notifier).removeTrip(tripId);
    ref.read(settlementsProvider.notifier).removeTrip(tripId);
    ref.read(bookingsProvider.notifier).removeTrip(tripId);
    ref.read(audienceProvider.notifier).removeTrip(tripId);
  }
}

// -------------------------------------------------------------- Members ----

final membersProvider = NotifierProvider<MembersNotifier, List<TripMember>>(
  MembersNotifier.new,
);

class MembersNotifier extends Notifier<List<TripMember>> {
  @override
  List<TripMember> build() =>
      ref.watch(dataModeProvider) == DataMode.mock ? mockMembers() : const [];

  /// Replaces every record (used by the backend sync).
  void replaceAll(List<TripMember> items) => state = items;

  TripMember? _find(String tripId, String userId) {
    for (final m in state) {
      if (m.tripId == tripId && m.userId == userId) return m;
    }
    return null;
  }

  void _replace(TripMember member) {
    state = [
      for (final m in state)
        if (m.id == member.id) member else m,
    ];
  }

  void addOwner(String tripId, String userId) {
    state = [
      ...state,
      TripMember(
        id: _newId('m'),
        tripId: tripId,
        userId: userId,
        role: TripRole.owner,
        status: MembershipStatus.active,
        createdAt: DateTime.now(),
        joinedAt: DateTime.now(),
      ),
    ];
  }

  /// Invites [userId]. Returns an error message if not allowed.
  String? invite({
    required String tripId,
    required String userId,
    required String invitedBy,
    TripRole role = TripRole.member,
    String message = '',
  }) {
    final existing = _find(tripId, userId);
    if (existing != null && existing.status != MembershipStatus.declined) {
      return switch (existing.status) {
        MembershipStatus.active => 'Already a member of this trip',
        MembershipStatus.invited => 'Already invited',
        MembershipStatus.requested => 'Has already requested to join',
        MembershipStatus.declined => null,
      };
    }
    if (existing != null) {
      state = state.where((m) => m.id != existing.id).toList();
    }
    state = [
      ...state,
      TripMember(
        id: _newId('m'),
        tripId: tripId,
        userId: userId,
        role: role,
        status: MembershipStatus.invited,
        createdAt: DateTime.now(),
        invitedBy: invitedBy,
        message: message,
      ),
    ];
    return null;
  }

  /// The current user asks to join a public trip.
  String? requestToJoin(String tripId, String userId, String message) {
    final existing = _find(tripId, userId);
    if (existing != null && existing.status != MembershipStatus.declined) {
      return 'You already have a ${existing.status.label.toLowerCase()} '
          'membership for this trip';
    }
    if (existing != null) {
      state = state.where((m) => m.id != existing.id).toList();
    }
    state = [
      ...state,
      TripMember(
        id: _newId('m'),
        tripId: tripId,
        userId: userId,
        role: TripRole.member,
        status: MembershipStatus.requested,
        createdAt: DateTime.now(),
        message: message,
      ),
    ];
    return null;
  }

  void cancelRequest(String memberId) =>
      state = state.where((m) => m.id != memberId).toList();

  /// Adds [userId] as an active member (a confirmed booking), or
  /// re-activates their earlier membership row.
  void addActive(String tripId, String userId) {
    final existing = _find(tripId, userId);
    if (existing != null) {
      _replace(
        existing.copyWith(
          status: MembershipStatus.active,
          joinedAt: DateTime.now(),
        ),
      );
      return;
    }
    state = [
      ...state,
      TripMember(
        id: _newId('m'),
        tripId: tripId,
        userId: userId,
        role: TripRole.member,
        status: MembershipStatus.active,
        createdAt: DateTime.now(),
        joinedAt: DateTime.now(),
      ),
    ];
  }

  void approve(String memberId) {
    final m = state.firstWhere((m) => m.id == memberId);
    _replace(
      m.copyWith(status: MembershipStatus.active, joinedAt: DateTime.now()),
    );
  }

  void decline(String memberId) {
    final m = state.firstWhere((m) => m.id == memberId);
    _replace(m.copyWith(status: MembershipStatus.declined));
  }

  void changeRole(String memberId, TripRole role) {
    final m = state.firstWhere((m) => m.id == memberId);
    _replace(m.copyWith(role: role));
  }

  void remove(String memberId) =>
      state = state.where((m) => m.id != memberId).toList();

  void removeTrip(String tripId) =>
      state = state.where((m) => m.tripId != tripId).toList();
}

// ------------------------------------------------------------ Itinerary ----

final itineraryProvider =
    NotifierProvider<ItineraryNotifier, List<ItineraryItem>>(
      ItineraryNotifier.new,
    );

class ItineraryNotifier extends Notifier<List<ItineraryItem>> {
  @override
  List<ItineraryItem> build() =>
      ref.watch(dataModeProvider) == DataMode.mock ? mockItinerary() : const [];

  /// Replaces every record (used by the backend sync).
  void replaceAll(List<ItineraryItem> items) => state = items;

  ItineraryItem add({
    required String tripId,
    required String title,
    required String location,
    required DateTime startsAt,
    DateTime? endsAt,
    required ActivityType type,
    required String createdBy,
    String notes = '',
    int estimatedCostCents = 0,
  }) {
    final item = ItineraryItem(
      id: _newId('i'),
      tripId: tripId,
      title: title,
      location: location,
      startsAt: startsAt,
      endsAt: endsAt,
      type: type,
      createdBy: createdBy,
      notes: notes,
      estimatedCostCents: estimatedCostCents,
    );
    state = [...state, item];
    return item;
  }

  void update(ItineraryItem item) {
    state = [
      for (final i in state)
        if (i.id == item.id) item else i,
    ];
  }

  void delete(String id) => state = state.where((i) => i.id != id).toList();

  void removeTrip(String tripId) =>
      state = state.where((i) => i.tripId != tripId).toList();
}

// ------------------------------------------------------------- Expenses ----

final expensesProvider = NotifierProvider<ExpensesNotifier, List<Expense>>(
  ExpensesNotifier.new,
);

class ExpensesNotifier extends Notifier<List<Expense>> {
  @override
  List<Expense> build() =>
      ref.watch(dataModeProvider) == DataMode.mock ? mockExpenses() : const [];

  /// Replaces every record (used by the backend sync).
  void replaceAll(List<Expense> items) => state = items;

  Expense add({
    required String tripId,
    required String title,
    required int amountCents,
    required ExpenseCategory category,
    required String paidBy,
    required DateTime date,
    required SplitMethod splitMethod,
    required Map<String, int> shares,
    required String createdBy,
    String notes = '',
    String? receiptPath,
  }) {
    final expense = Expense(
      id: _newId('e'),
      tripId: tripId,
      title: title,
      amountCents: amountCents,
      category: category,
      paidBy: paidBy,
      date: date,
      splitMethod: splitMethod,
      shares: shares,
      createdBy: createdBy,
      notes: notes,
      receiptPath: receiptPath,
    );
    state = [expense, ...state];
    return expense;
  }

  void update(Expense expense) {
    state = [
      for (final e in state)
        if (e.id == expense.id) expense else e,
    ];
  }

  void delete(String id) => state = state.where((e) => e.id != id).toList();

  void removeTrip(String tripId) =>
      state = state.where((e) => e.tripId != tripId).toList();
}

// ---------------------------------------------------------- Settlements ----

final settlementsProvider =
    NotifierProvider<SettlementsNotifier, List<Settlement>>(
      SettlementsNotifier.new,
    );

class SettlementsNotifier extends Notifier<List<Settlement>> {
  @override
  List<Settlement> build() => ref.watch(dataModeProvider) == DataMode.mock
      ? mockSettlements()
      : const [];

  /// Replaces every record (used by the backend sync).
  void replaceAll(List<Settlement> items) => state = items;

  Settlement record({
    required String tripId,
    required String fromUserId,
    required String toUserId,
    required int amountCents,
    required String recordedBy,
    required String method,
    String note = '',
  }) {
    // If the receiver records it, it is confirmed immediately.
    final confirmed = recordedBy == toUserId;
    final settlement = Settlement(
      id: _newId('s'),
      tripId: tripId,
      fromUserId: fromUserId,
      toUserId: toUserId,
      amountCents: amountCents,
      status: confirmed ? SettlementStatus.confirmed : SettlementStatus.pending,
      recordedAt: DateTime.now(),
      recordedBy: recordedBy,
      method: method,
      note: note,
      resolvedAt: confirmed ? DateTime.now() : null,
    );
    state = [settlement, ...state];
    return settlement;
  }

  void setStatus(String id, SettlementStatus status) {
    state = [
      for (final s in state)
        if (s.id == id)
          s.copyWith(status: status, resolvedAt: DateTime.now())
        else
          s,
    ];
  }

  void removeTrip(String tripId) =>
      state = state.where((s) => s.tripId != tripId).toList();
}

// -------------------------------------------------------- Notifications ----

final notificationsProvider =
    NotifierProvider<NotificationsNotifier, List<AppNotification>>(
      NotificationsNotifier.new,
    );

class NotificationsNotifier extends Notifier<List<AppNotification>> {
  @override
  List<AppNotification> build() => ref.watch(dataModeProvider) == DataMode.mock
      ? mockNotifications()
      : const [];

  /// Replaces every record (used by the backend sync).
  void replaceAll(List<AppNotification> items) => state = items;

  void markRead(String id, [bool read = true]) {
    state = [
      for (final n in state)
        if (n.id == id) n.copyWith(isRead: read) else n,
    ];
  }

  void markAllRead() =>
      state = [for (final n in state) n.copyWith(isRead: true)];

  void delete(String id) => state = state.where((n) => n.id != id).toList();

  void clearAll() => state = const [];

  /// Adds a local notification (used to echo the user's own demo actions).
  void push({
    required NotificationType type,
    required String title,
    required String body,
    String? tripId,
    String? actorId,
  }) {
    state = [
      AppNotification(
        id: _newId('n'),
        type: type,
        title: title,
        body: body,
        tripId: tripId,
        actorId: actorId,
        createdAt: DateTime.now(),
      ),
      ...state,
    ];
  }
}

// ------------------------------------------------------------- Bookings ----

/// Booking requests the signed-in user can see: their own, and those for
/// tours they own or administer (the database enforces this).
final bookingsProvider = NotifierProvider<BookingsNotifier, List<TourBooking>>(
  BookingsNotifier.new,
);

class BookingsNotifier extends Notifier<List<TourBooking>> {
  @override
  List<TourBooking> build() =>
      ref.watch(dataModeProvider) == DataMode.mock ? mockBookings() : const [];

  /// Replaces every record (used by the backend sync).
  void replaceAll(List<TourBooking> items) => state = items;

  void add(TourBooking booking) => state = [booking, ...state];

  void update(TourBooking booking) {
    state = [
      for (final b in state)
        if (b.id == booking.id) booking else b,
    ];
  }

  void removeTrip(String tripId) =>
      state = state.where((b) => b.tripId != tripId).toList();
}

// ------------------------------------------------------------ Group chat ----

/// Loaded group-chat messages, for every trip whose chat was opened. Only
/// trips where the user is an active member ever have any (the database
/// enforces this; demo mode mirrors it).
final chatMessagesProvider =
    NotifierProvider<ChatMessagesNotifier, List<ChatMessage>>(
      ChatMessagesNotifier.new,
    );

class ChatMessagesNotifier extends Notifier<List<ChatMessage>> {
  @override
  List<ChatMessage> build() => const [];

  /// Replaces one trip's messages (after loading its history).
  void replaceTrip(String tripId, List<ChatMessage> items) {
    state = [...state.where((m) => m.tripId != tripId), ...items];
  }

  /// Adds a message, or replaces one with the same id (live updates and
  /// the answer to "send" can both deliver it).
  void upsert(ChatMessage message) {
    state = [...state.where((m) => m.id != message.id), message];
  }

  void removeTrip(String tripId) =>
      state = state.where((m) => m.tripId != tripId).toList();

  void clear() => state = const [];
}

/// Unread group-chat messages per trip id.
final chatUnreadProvider =
    NotifierProvider<ChatUnreadNotifier, Map<String, int>>(
      ChatUnreadNotifier.new,
    );

class ChatUnreadNotifier extends Notifier<Map<String, int>> {
  @override
  Map<String, int> build() => const {};

  void replaceAll(Map<String, int> counts) => state = counts;

  void markRead(String tripId) => state = {...state}..remove(tripId);

  void increment(String tripId) =>
      state = {...state, tripId: (state[tripId] ?? 0) + 1};
}

// ------------------------------------------------------------- Audience ----

/// People selected to see Custom tours: all entries for tours the user
/// manages, and the user's own entries.
final audienceProvider =
    NotifierProvider<AudienceNotifier, List<AudienceEntry>>(
      AudienceNotifier.new,
    );

class AudienceNotifier extends Notifier<List<AudienceEntry>> {
  @override
  List<AudienceEntry> build() =>
      ref.watch(dataModeProvider) == DataMode.mock ? mockAudience() : const [];

  /// Replaces every record (used by the backend sync).
  void replaceAll(List<AudienceEntry> items) => state = items;

  void add(AudienceEntry entry) => state = [...state, entry];

  void remove(String id) => state = state.where((a) => a.id != id).toList();

  void removeTrip(String tripId) =>
      state = state.where((a) => a.tripId != tripId).toList();
}

// ------------------------------------------------------ Server balances ----

/// Balances computed by the database view `trip_member_balances`, by trip id.
/// Filled by the backend sync. Empty in demo mode, where balances are
/// calculated on the device instead.
final serverBalancesProvider =
    NotifierProvider<ServerBalancesNotifier, Map<String, List<MemberBalance>>>(
      ServerBalancesNotifier.new,
    );

class ServerBalancesNotifier
    extends Notifier<Map<String, List<MemberBalance>>> {
  @override
  Map<String, List<MemberBalance>> build() => const {};

  void replaceAll(Map<String, List<MemberBalance>> value) => state = value;
}
