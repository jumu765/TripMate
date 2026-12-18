// The one place screens go to change data.
//
// `backendProvider` returns a [MockBackend] in demo mode and a
// [SupabaseBackend] when the app is connected to Supabase. Both keep the
// record notifiers in `repositories.dart` up to date, so screens read data
// the same way in either mode.
//
// Every method throws a [BackendFailure] with a user-friendly message when
// the operation is refused or fails.

import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/config/app_config.dart';
import '../models/app_user.dart';
import '../models/booking.dart';
import '../models/expense.dart';
import '../models/itinerary_item.dart';
import '../models/trip.dart';
import '../models/trip_member.dart';
import 'mock_backend.dart';
import 'supabase_backend.dart';

export 'backend_failure.dart';
export 'supabase_backend.dart' show PartialFailure;

abstract class TripMateBackend {
  DataMode get mode;

  /// Reloads every record the signed-in user can see.
  Future<void> refresh();

  /// Forgets all cached records (after sign-out).
  void clear();

  // ------------------------------------------------------------ Profile --

  /// Saves name, phone, country, bio and colour. If [AppUser.avatarPath] is
  /// a local file it is uploaded; null removes the photo; a URL keeps it.
  Future<void> updateProfile(AppUser user);

  Future<void> updateNotificationPrefs(Map<String, bool> prefs);

  // -------------------------------------------------------------- Trips --

  /// Creates a trip owned by the signed-in user and returns its id.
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
  });

  /// Saves trip details, cover photo and member permissions.
  Future<void> updateTrip(Trip trip);

  Future<void> setTripArchived(String tripId, bool archived);
  Future<void> setTripCancelled(String tripId, bool cancelled);
  Future<void> deleteTrip(String tripId);
  Future<void> leaveTrip(String tripId);

  // ------------------------------------------------------------ Members --

  Future<void> inviteMember({
    required String tripId,
    required String email,
    TripRole role = TripRole.member,
    String message = '',
  });

  Future<void> respondToInvitation(
    TripMember invitation, {
    required bool accept,
  });

  Future<void> revokeInvitation(TripMember invitation);
  Future<void> requestToJoin(String tripId, String message);
  Future<void> cancelJoinRequest(TripMember request);
  Future<void> reviewJoinRequest(TripMember request, {required bool approve});
  Future<void> changeMemberRole(TripMember member, TripRole role);
  Future<void> removeMember(TripMember member);

  // ---------------------------------------------- Audience (Custom tours) --

  /// Lets the person with [email] see a Custom tour. Owner/admins only.
  Future<void> addAudience(String tripId, String email);

  Future<void> removeAudience(AudienceEntry entry);

  // ----------------------------------------------------------- Bookings --

  /// Sends a booking request and returns it. Retrying with the same
  /// [BookingRequest.clientToken] returns the same booking.
  Future<TourBooking> submitBooking(BookingRequest request);

  /// The person who booked cancels their pending or confirmed booking.
  Future<void> cancelBooking(TourBooking booking);

  /// Tour owner/admins: confirm or reject a pending booking, or cancel a
  /// confirmed one.
  Future<void> reviewBooking(
    TourBooking booking,
    BookingStatus status, {
    String note = '',
  });

  // ---------------------------------------------------------- Itinerary --

  /// Adds an activity and returns its id.
  Future<String> addActivity({
    required String tripId,
    required String title,
    required String location,
    required DateTime startsAt,
    DateTime? endsAt,
    required ActivityType type,
    String notes = '',
    int estimatedCostCents = 0,
  });

  Future<void> updateActivity(ItineraryItem item);
  Future<void> deleteActivity(String id);

  // ----------------------------------------------------------- Expenses --

  /// Creates an expense and returns its id. The backend recalculates the
  /// shares from [splitMethod], the participants in [shares] and
  /// [percents]; [shares] holds exact amounts for custom splits.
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
  });

  Future<void> updateExpense(
    Expense expense, {
    Map<String, double> percents = const {},
  });

  Future<void> deleteExpense(String id);

  // -------------------------------------------------------- Settlements --

  /// Records a payment and returns its id. It is confirmed at once when the
  /// receiver records it, otherwise it waits for the receiver.
  Future<String> recordSettlement({
    required String tripId,
    required String fromUserId,
    required String toUserId,
    required int amountCents,
    required String method,
    String note = '',
  });

  Future<void> respondToSettlement(String id, {required bool confirm});

  // ------------------------------------------------------ Notifications --

  Future<void> markNotificationRead(String id, {bool read = true});
  Future<void> markAllNotificationsRead();
  Future<void> deleteNotification(String id);
  Future<void> clearNotifications();

  // --------------------------------------------------------- Group chat --
  // Active members only (the owner included); the database refuses
  // everyone else, for reading, sending and live updates.

  /// Loads the latest messages of [tripId] into chatMessagesProvider.
  Future<void> loadMessages(String tripId);

  /// Sends a message to the trip's group chat.
  Future<void> sendMessage(String tripId, String body);

  /// Marks the trip's chat (and its message notification) as read.
  Future<void> markChatRead(String tripId);

  /// Starts live delivery of new messages for [tripId]. Call the returned
  /// function to stop.
  void Function() watchMessages(String tripId);
}

/// Success text: demo mode adds that the change stayed on the device.
String savedMessage(TripMateBackend backend, String message) =>
    backend.mode == DataMode.mock ? '$message on this device' : message;

final backendProvider = Provider<TripMateBackend>((ref) {
  return switch (ref.watch(dataModeProvider)) {
    DataMode.mock => MockBackend(ref),
    DataMode.supabase => SupabaseBackend(
      ref,
      ref.watch(supabaseClientProvider),
    ),
  };
});

/// Loading state of the backend sync, for loading / error / retry UI.
class SyncStatus {
  const SyncStatus({
    this.loading = false,
    this.loadedOnce = false,
    this.error,
    this.lastSynced,
  });

  final bool loading;

  /// True after the first successful load since sign-in.
  final bool loadedOnce;

  /// The last failure, cleared by the next successful load.
  final BackendFailureView? error;
  final DateTime? lastSynced;
}

/// What the UI needs to know about a sync failure.
class BackendFailureView {
  const BackendFailureView(this.message, {this.isNetwork = false});
  final String message;
  final bool isNetwork;
}

final syncStatusProvider = NotifierProvider<SyncStatusNotifier, SyncStatus>(
  SyncStatusNotifier.new,
);

class SyncStatusNotifier extends Notifier<SyncStatus> {
  @override
  SyncStatus build() => ref.watch(dataModeProvider) == DataMode.mock
      ? const SyncStatus(loadedOnce: true)
      : const SyncStatus();

  void started() => state = SyncStatus(
    loading: true,
    loadedOnce: state.loadedOnce,
    error: state.error,
    lastSynced: state.lastSynced,
  );

  void succeeded() =>
      state = SyncStatus(loadedOnce: true, lastSynced: DateTime.now());

  void failed(String message, {bool isNetwork = false}) => state = SyncStatus(
    loadedOnce: state.loadedOnce,
    error: BackendFailureView(message, isNetwork: isNetwork),
    lastSynced: state.lastSynced,
  );

  void reset() => state = const SyncStatus();
}
