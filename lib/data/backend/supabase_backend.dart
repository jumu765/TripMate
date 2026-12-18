// BACKEND MODE: every operation goes to Supabase.
//
// Changes go through database functions (RPCs) or row-level-secured table
// updates. The server validates permissions, totals and balances; nothing
// here is trusted for security. After each change the record cache is
// reloaded from the server, so screens always show what the database holds.
//
// Only the public publishable key is used. Never pass a service-role
// client to this class.

import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import '../../core/config/app_config.dart';
import '../../core/logic/balance_calculator.dart';
import '../../core/logic/booking_rules.dart';
import '../../core/services/image_upload.dart';
import '../../core/services/preferences.dart';
import '../../core/utils/image_source.dart';
import '../../features/auth/auth_controller.dart';
import '../models/app_notification.dart';
import '../models/app_user.dart';
import '../models/booking.dart';
import '../models/expense.dart';
import '../models/itinerary_item.dart';
import '../models/trip.dart';
import '../models/trip_member.dart';
import '../repositories/repositories.dart';
import 'backend.dart';
import 'mappers.dart';

/// The operation itself succeeded, but a follow-up step (such as uploading
/// a photo) failed. [id] is the record that was created.
class PartialFailure extends BackendFailure {
  const PartialFailure(this.id, super.message, {super.cause});
  final String id;
}

class SupabaseBackend implements TripMateBackend {
  SupabaseBackend(this._ref, this._db);

  final Ref _ref;
  final SupabaseClient _db;

  static const _timeout = Duration(seconds: 30);

  /// Signed image URLs are re-created on every sync; a week is plenty.
  static const _signedUrlSeconds = 60 * 60 * 24 * 7;

  Future<void>? _inflight;
  bool _again = false;

  String get _uid {
    final id = _db.auth.currentUser?.id;
    if (id == null) {
      throw const BackendFailure(
        'Your session has ended. Please sign in again.',
      );
    }
    return id;
  }

  @override
  DataMode get mode => DataMode.supabase;

  // ------------------------------------------------------------ Helpers --

  /// Runs [op], maps errors to [BackendFailure], then reloads the cache.
  /// A failed reload after a successful change does not fail the change;
  /// it is reported through [syncStatusProvider] instead.
  Future<T> _change<T>(Future<T> Function() op) async {
    final T result;
    try {
      result = await op().timeout(_timeout);
    } catch (e) {
      throw BackendFailure.from(e);
    }
    await refresh();
    return result;
  }

  Future<void> _rpc(String fn, Map<String, dynamic> params) =>
      _db.rpc<dynamic>(fn, params: params);

  Future<Map<String, dynamic>> _rpcRow(
    String fn,
    Map<String, dynamic> params,
  ) async {
    final result = await _db.rpc<dynamic>(fn, params: params);
    if (result is Map<String, dynamic>) return result;
    if (result is List && result.isNotEmpty) {
      return result.first as Map<String, dynamic>;
    }
    throw const BackendFailure('The server returned no result.');
  }

  /// Update/delete that must touch exactly the row it names. RLS hides rows
  /// the user may not change, which shows up as zero affected rows.
  Future<void> _expectRow(Future<List<Map<String, dynamic>>> query) async {
    final rows = await query;
    if (rows.isEmpty) {
      throw const BackendFailure(
        "You don't have permission to change this, or it no longer exists.",
      );
    }
  }

  /// Storage size limits per bucket (migration 010).
  static const _bucketLimits = {
    'avatars': 2 * 1024 * 1024,
    'trip-covers': 5 * 1024 * 1024,
    'receipts': 10 * 1024 * 1024,
  };

  /// Uploads a picked image to `<basePath>.<ext>` and returns the stored
  /// path. Works with phone file paths and browser `blob:` addresses. JPEG,
  /// PNG and WebP are kept; other formats (and oversized images) are
  /// converted on the device so every browser and phone can show them.
  Future<({String path, String contentType, int size})> _upload(
    String bucket,
    String basePath,
    String localFile,
  ) async {
    final PreparedImage image;
    try {
      image = await prepareImageForUpload(
        localFile,
        maxBytes: _bucketLimits[bucket]!,
      );
    } on UnreadableImageException {
      throw const BackendFailure(
        "This photo couldn't be read on this device. Try another photo, "
        'or save it as JPEG or PNG first.',
      );
    }
    final path = '$basePath.${image.extension}';
    await _db.storage
        .from(bucket)
        .uploadBinary(
          path,
          image.bytes,
          fileOptions: FileOptions(
            contentType: image.contentType,
            upsert: false,
          ),
        );
    return (
      path: path,
      contentType: image.contentType,
      size: image.bytes.length,
    );
  }

  String _stamp() => DateTime.now().millisecondsSinceEpoch.toString();

  Future<void> _removeFiles(String bucket, List<String> paths) async {
    if (paths.isEmpty) return;
    try {
      await _db.storage.from(bucket).remove(paths);
    } catch (e) {
      debugPrint('TripMate: could not remove $bucket files: $e');
    }
  }

  Future<Map<String, String>> _signed(String bucket, Set<String> paths) async {
    if (paths.isEmpty) return const {};
    try {
      final urls = await _db.storage
          .from(bucket)
          .createSignedUrlsResult(paths.toList(), _signedUrlSeconds);
      return {
        for (final u in urls)
          if (u is SignedUrlSuccess) u.path: u.signedUrl,
      };
    } catch (e) {
      // Images are optional: show the placeholder art instead.
      debugPrint('TripMate: could not sign $bucket URLs: $e');
      return const {};
    }
  }

  // -------------------------------------------------------------- Sync --

  @override
  Future<void> refresh() {
    if (_inflight != null) {
      // A load is running; run one more afterwards so it sees this change.
      _again = true;
      return _inflight!;
    }
    final status = _ref.read(syncStatusProvider.notifier);
    Future<void> run() async {
      do {
        _again = false;
        status.started();
        try {
          await _load().timeout(_timeout);
          // The app may have closed during the load (e.g. right after
          // signing out); then there is nothing left to update.
          if (!_ref.mounted) return;
          status.succeeded();
        } catch (e) {
          if (!_ref.mounted) return;
          final f = BackendFailure.from(e);
          debugPrint('TripMate: sync failed: ${f.cause ?? f}');
          status.failed(f.message, isNetwork: f.isNetwork);
        }
      } while (_again);
    }

    _inflight = run().whenComplete(() => _inflight = null);
    return _inflight!;
  }

  @override
  void clear() {
    _ref.read(usersProvider.notifier).replaceAll(const []);
    _ref.read(tripsProvider.notifier).replaceAll(const []);
    _ref.read(membersProvider.notifier).replaceAll(const []);
    _ref.read(itineraryProvider.notifier).replaceAll(const []);
    _ref.read(expensesProvider.notifier).replaceAll(const []);
    _ref.read(settlementsProvider.notifier).replaceAll(const []);
    _ref.read(notificationsProvider.notifier).replaceAll(const []);
    _ref.read(serverBalancesProvider.notifier).replaceAll(const {});
    _ref.read(bookingsProvider.notifier).replaceAll(const []);
    _ref.read(audienceProvider.notifier).replaceAll(const []);
    _ref.read(chatMessagesProvider.notifier).clear();
    _ref.read(chatUnreadProvider.notifier).replaceAll(const {});
    _ref.read(syncStatusProvider.notifier).reset();
  }

  Future<void> _load() async {
    final user = _db.auth.currentUser;
    // Signed out, an unconfirmed sign-up, or a sign-in still waiting for its
    // login email code (never treated as signed in): load what guests may
    // see. The database refuses anything more to such a session anyway.
    if (user == null ||
        user.emailConfirmedAt == null ||
        !_ref.read(authProvider).isSignedIn) {
      return _loadGuest();
    }
    final uid = user.id;

    final r = await Future.wait<dynamic>([
      _db.from('profiles').select(),
      _db.from('trip_members').select(),
      _db
          .from('trip_invitations')
          .select()
          .eq('status', 'pending')
          .gt('expires_at', DateTime.now().toUtc().toIso8601String()),
      _db.from('trip_join_requests').select().eq('status', 'pending'),
      _db.from('itinerary_days').select('id, trip_id, day_date'),
      _db.from('itinerary_activities').select(),
      _db
          .from('expenses')
          .select(
            '*, expense_splits(user_id, share_amount, share_percent), '
            'expense_receipts(id, storage_path, created_at)',
          ),
      _db.from('settlements').select(),
      _db
          .from('notifications')
          .select()
          .order('created_at', ascending: false)
          .limit(200),
      _db.from('notification_preferences').select().eq('user_id', uid),
      _db.from('trip_member_balances').select(),
      _db.rpc<dynamic>('explore_trips', params: {'p_limit': 100}),
      // RLS: own bookings, plus bookings for tours the user manages.
      _db
          .from('trip_bookings')
          .select()
          .order('created_at', ascending: false)
          .limit(500),
      // RLS: own entries, plus the audience of tours the user manages.
      _db.from('trip_audience').select(),
      _db.rpc<dynamic>('shared_trips'),
      // Unread group-chat messages per trip (active memberships only).
      _db.rpc<dynamic>('trip_chat_unread'),
    ]);

    List<DbRow> rows(int i) => (r[i] as List).cast<DbRow>();
    final profiles = rows(0);
    final memberRows = rows(1);
    final invitationRows = rows(2);
    final requestRows = rows(3);
    final dayRows = rows(4);
    final activityRows = rows(5);
    final expenseRows = rows(6);
    final settlementRows = rows(7);
    final notificationRows = rows(8);
    final prefRows = rows(9);
    final balanceRows = rows(10);
    final exploreRows = rows(11);
    final bookingRows = rows(12);
    final audienceRows = rows(13);
    final sharedRows = rows(14);
    final unreadRows = rows(15);

    // Trips the user is connected to: memberships (current or past),
    // invitations and join requests. Public trips come from explore_trips.
    final tripIds = <String>{
      for (final m in memberRows) m['trip_id'] as String,
      for (final i in invitationRows) i['trip_id'] as String,
      for (final q in requestRows) q['trip_id'] as String,
      for (final b in bookingRows) b['trip_id'] as String,
      for (final a in audienceRows) a['trip_id'] as String,
    };
    final tripRows = tripIds.isEmpty
        ? <DbRow>[]
        : (await _db.from('trips').select().inFilter('id', tripIds.toList()))
              .cast<DbRow>();

    // Signed out meanwhile, or the app closed: drop this result.
    if (!_ref.mounted || _db.auth.currentUser?.id != uid) return;

    // Signed URLs for images, one batch per bucket.
    final receiptByExpense = <String, DbRow>{};
    for (final e in expenseRows) {
      final receipts =
          (e['expense_receipts'] as List? ?? const []).cast<DbRow>()..sort(
            (a, b) => (b['created_at'] as String).compareTo(
              a['created_at'] as String,
            ),
          );
      if (receipts.isNotEmpty) {
        receiptByExpense[e['id'] as String] = receipts.first;
      }
    }
    final signed = await Future.wait([
      _signed('avatars', {
        for (final p in profiles)
          if (p['avatar_path'] != null) p['avatar_path'] as String,
      }),
      _signed('trip-covers', {
        for (final t in [...tripRows, ...exploreRows, ...sharedRows])
          if (t['cover_path'] != null) t['cover_path'] as String,
      }),
      _signed('receipts', {
        for (final rc in receiptByExpense.values) rc['storage_path'] as String,
      }),
    ]);
    final avatarUrls = signed[0],
        coverUrls = signed[1],
        receiptUrls = signed[2];

    // People.
    final users = <String, AppUser>{
      for (final p in profiles)
        p['id'] as String: userFromRow(
          p,
          avatarUrl: avatarUrls[p['avatar_path']],
        ),
    };
    for (final t in [...exploreRows, ...sharedRows]) {
      final ownerId = t['owner_id'] as String;
      users.putIfAbsent(
        ownerId,
        () => AppUser(
          id: ownerId,
          name: t['owner_name'] as String? ?? 'Trip owner',
          email: '',
          country: '',
          colorIndex: (t['owner_color'] as num?)?.toInt() ?? 0,
          joinedAt: DateTime.now(),
        ),
      );
    }
    for (final i in invitationRows) {
      if (i['invited_user_id'] == null) {
        final email = i['invited_email'] as String;
        final id = emailInviteeId(email);
        users.putIfAbsent(
          id,
          () => AppUser(
            id: id,
            name: email,
            email: email,
            country: '',
            joinedAt: DateTime.now(),
          ),
        );
      }
    }

    // Trips.
    final exploreCounts = {
      for (final t in [...exploreRows, ...sharedRows])
        t['id'] as String: (t['member_count'] as num).toInt(),
    };
    final trips = <String, Trip>{
      for (final t in tripRows)
        t['id'] as String: tripFromRow(
          t,
          coverUrl: coverUrls[t['cover_path']],
          memberCount: exploreCounts[t['id']],
        ),
    };
    for (final t in sharedRows) {
      trips.putIfAbsent(
        t['id'] as String,
        () => tripFromRow(
          t,
          coverUrl: coverUrls[t['cover_path']],
          memberCount: exploreCounts[t['id']],
        ),
      );
    }
    for (final t in exploreRows) {
      trips.putIfAbsent(
        t['id'] as String,
        () => tripFromRow(
          {...t, 'visibility': 'public'},
          coverUrl: coverUrls[t['cover_path']],
          memberCount: exploreCounts[t['id']],
        ),
      );
    }

    // Memberships, invitations and join requests share one list, as in the
    // UI model; `status` tells them apart.
    final members = <TripMember>[
      for (final m in memberRows)
        if (m['status'] == 'active') memberFromRow(m),
      for (final i in invitationRows) invitationFromRow(i),
      for (final q in requestRows) joinRequestFromRow(q),
    ];

    final days = {
      for (final d in dayRows)
        d['id'] as String: dateFrom(d['day_date'] as String),
    };
    final itinerary = <ItineraryItem>[
      for (final a in activityRows)
        if (days[a['day_id']] != null) activityFromRow(a, days[a['day_id']]!),
    ];

    final expenses = <Expense>[
      for (final e in expenseRows)
        expenseFromRow(
          e,
          receiptUrl: receiptUrls[receiptByExpense[e['id']]?['storage_path']],
          receiptId: receiptByExpense[e['id']]?['id'] as String?,
        ),
    ]..sort((a, b) => b.date.compareTo(a.date));

    final balances = <String, List<MemberBalance>>{};
    for (final b in balanceRows) {
      final active = b['member_status'] == 'active';
      final net = paisaFrom(b['net']);
      if (!active && net == 0) continue;
      (balances[b['trip_id'] as String] ??= []).add(
        MemberBalance(
          userId: b['user_id'] as String,
          paidCents: paisaFrom(b['paid']),
          shareCents: paisaFrom(b['share']),
          sentCents: paisaFrom(b['sent']),
          receivedCents: paisaFrom(b['received']),
        ),
      );
    }

    _ref.read(usersProvider.notifier).replaceAll(users.values.toList());
    _ref.read(tripsProvider.notifier).replaceAll(trips.values.toList());
    _ref.read(membersProvider.notifier).replaceAll(members);
    _ref.read(itineraryProvider.notifier).replaceAll(itinerary);
    _ref.read(expensesProvider.notifier).replaceAll(expenses);
    _ref.read(settlementsProvider.notifier).replaceAll([
      for (final s in settlementRows) settlementFromRow(s),
    ]);
    _ref.read(notificationsProvider.notifier).replaceAll([
      for (final n in notificationRows) notificationFromRow(n),
    ]);
    _ref.read(serverBalancesProvider.notifier).replaceAll(balances);
    _ref.read(bookingsProvider.notifier).replaceAll([
      for (final b in bookingRows) bookingFromRow(b),
    ]);
    _ref.read(audienceProvider.notifier).replaceAll([
      for (final a in audienceRows) audienceFromRow(a),
    ]);
    _ref.read(chatUnreadProvider.notifier).replaceAll({
      for (final u in unreadRows)
        u['trip_id'] as String: (u['unread'] as num).toInt(),
    });
    if (prefRows.isNotEmpty) {
      final p = prefRows.first;
      _ref.read(notificationPrefsProvider.notifier).replaceAll({
        for (final key in NotificationPrefsNotifier.defaults.keys)
          key: p[key] as bool? ?? NotificationPrefsNotifier.defaults[key]!,
      });
    }
  }

  /// Guests (signed out): listed Public tours, their itineraries and cover
  /// photos, through the guest_* functions (migration 018). Nothing
  /// personal: no members, bookings, expenses or notifications.
  Future<void> _loadGuest() async {
    final session = _db.auth.currentUser?.id;
    final tripRows = ((await _db.rpc<dynamic>(
      'guest_explore_trips',
      params: {'p_limit': 100},
    )) as List).cast<DbRow>();
    final ids = [for (final t in tripRows) t['id'] as String];
    final results = await Future.wait<dynamic>([
      ids.isEmpty
          ? Future<List<dynamic>>.value(const [])
          : _db.rpc<dynamic>(
              'guest_trip_itinerary',
              params: {'p_trip_ids': ids},
            ),
      _signed('trip-covers', {
        for (final t in tripRows)
          if (t['cover_path'] != null) t['cover_path'] as String,
      }),
    ]);
    // Signed in meanwhile, or the app closed: drop this result.
    if (!_ref.mounted || _db.auth.currentUser?.id != session) return;
    final activityRows = (results[0] as List).cast<DbRow>();
    final coverUrls = results[1] as Map<String, String>;

    final owners = <String, AppUser>{
      for (final t in tripRows)
        t['owner_id'] as String: AppUser(
          id: t['owner_id'] as String,
          name: t['owner_name'] as String? ?? 'Tour organiser',
          email: '',
          country: '',
          colorIndex: (t['owner_color'] as num?)?.toInt() ?? 0,
          joinedAt: DateTime.now(),
        ),
    };
    clear();
    _ref.read(usersProvider.notifier).replaceAll(owners.values.toList());
    _ref.read(tripsProvider.notifier).replaceAll([
      for (final t in tripRows)
        tripFromRow(
          {...t, 'visibility': 'public'},
          coverUrl: coverUrls[t['cover_path']],
          memberCount: (t['member_count'] as num?)?.toInt(),
        ),
    ]);
    _ref.read(itineraryProvider.notifier).replaceAll([
      for (final a in activityRows)
        activityFromRow(a, dateFrom(a['day_date'] as String)),
    ]);
  }

  // ------------------------------------------------------------ Profile --

  @override
  Future<void> updateProfile(AppUser user) => _change(() async {
    final uid = _uid;
    final current = await _db
        .from('profiles')
        .select('avatar_path')
        .eq('id', uid)
        .single();
    final oldPath = current['avatar_path'] as String?;
    final values = <String, dynamic>{
      'full_name': user.name.trim(),
      'phone': user.phone.trim(),
      'country': user.country.trim(),
      'bio': user.bio.trim(),
    };
    String? uploaded;
    final avatar = user.avatarPath;
    if (avatar == null) {
      values['avatar_path'] = null;
    } else if (!isRemoteImage(avatar)) {
      uploaded = (await _upload(
        'avatars',
        '$uid/avatar-${_stamp()}',
        avatar,
      )).path;
      values['avatar_path'] = uploaded;
    }
    try {
      await _expectRow(
        _db.from('profiles').update(values).eq('id', uid).select('id'),
      );
    } catch (_) {
      if (uploaded != null) await _removeFiles('avatars', [uploaded]);
      rethrow;
    }
    if (oldPath != null && values.containsKey('avatar_path')) {
      await _removeFiles('avatars', [oldPath]);
    }
  });

  @override
  Future<void> updateNotificationPrefs(Map<String, bool> prefs) async {
    try {
      await _expectRow(
        _db
            .from('notification_preferences')
            .update({
              for (final key in NotificationPrefsNotifier.defaults.keys)
                if (prefs.containsKey(key)) key: prefs[key],
            })
            .eq('user_id', _uid)
            .select('user_id'),
      ).timeout(_timeout);
    } catch (e) {
      throw BackendFailure.from(e);
    }
  }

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
    final id = await _change(() async {
      final row = await _db
          .from('trips')
          .insert({
            'title': title.trim(),
            'destination': destination.trim(),
            'description': description.trim(),
            'start_date': dateString(startDate),
            'end_date': dateString(endDate),
            'budget': moneyString(budgetCents),
            'visibility': visibilityToDb(visibility),
            'category': category.name,
            'cover_style': coverStyle % 7,
            'max_members': ?maxMembers,
          })
          .select('id')
          .single();
      return row['id'] as String;
    });
    if (coverImagePath != null && !isRemoteImage(coverImagePath)) {
      try {
        await _setCover(id, coverImagePath, oldPath: null);
        await refresh();
      } catch (e) {
        throw PartialFailure(
          id,
          'Trip created, but the cover photo could not be uploaded: '
          '${BackendFailure.from(e).message}',
          cause: e,
        );
      }
    }
    return id;
  }

  Future<void> _setCover(
    String tripId,
    String? localFile, {
    required String? oldPath,
  }) async {
    String? path;
    if (localFile != null) {
      path = (await _upload(
        'trip-covers',
        '$tripId/cover-${_stamp()}',
        localFile,
      )).path;
    }
    try {
      await _expectRow(
        _db
            .from('trips')
            .update({'cover_path': path})
            .eq('id', tripId)
            .select('id'),
      );
    } catch (_) {
      if (path != null) await _removeFiles('trip-covers', [path]);
      rethrow;
    }
    if (oldPath != null) await _removeFiles('trip-covers', [oldPath]);
  }

  @override
  Future<void> updateTrip(Trip trip) => _change(() async {
    final current = await _db.from('trips').select().eq('id', trip.id).single();
    final values = <String, dynamic>{
      'title': trip.title.trim(),
      'destination': trip.destination.trim(),
      'description': trip.description.trim(),
      'start_date': dateString(trip.startDate),
      'end_date': dateString(trip.endDate),
      'budget': moneyString(trip.budgetCents),
      'category': trip.category.name,
      'cover_style': trip.coverStyle % 7,
      'max_members': trip.maxMembers,
    };
    // Send visibility only when it changed, so an older 'invite_only' trip
    // (shown as Private, same rules) keeps its stored value.
    if (visibilityFromDb(current['visibility'] as String? ?? 'private') !=
        trip.visibility) {
      values['visibility'] = visibilityToDb(trip.visibility);
    }
    // Only the owner may change permissions; send them only when changed
    // so admins can still edit the other details.
    void perm(String column, bool value) {
      if (current[column] != value) values[column] = value;
    }

    perm('member_can_add_expenses', trip.memberCanAddExpenses);
    perm('member_can_edit_own_expenses', trip.memberCanEditOwnExpenses);
    perm('member_can_add_itinerary', trip.memberCanAddItinerary);
    perm('member_can_invite', trip.memberCanInvite);

    await _expectRow(
      _db.from('trips').update(values).eq('id', trip.id).select('id'),
    );

    final oldCover = current['cover_path'] as String?;
    final cover = trip.coverImagePath;
    if (cover == null && oldCover != null) {
      await _setCover(trip.id, null, oldPath: oldCover);
    } else if (cover != null && !isRemoteImage(cover)) {
      await _setCover(trip.id, cover, oldPath: oldCover);
    }
  });

  @override
  Future<void> setTripArchived(String tripId, bool archived) => _change(
    () => _expectRow(
      _db
          .from('trips')
          .update({
            'archived_at': archived
                ? DateTime.now().toUtc().toIso8601String()
                : null,
          })
          .eq('id', tripId)
          .select('id'),
    ),
  );

  @override
  Future<void> setTripCancelled(String tripId, bool cancelled) => _change(
    () => _expectRow(
      _db
          .from('trips')
          .update({
            'cancelled_at': cancelled
                ? DateTime.now().toUtc().toIso8601String()
                : null,
          })
          .eq('id', tripId)
          .select('id'),
    ),
  );

  @override
  Future<void> deleteTrip(String tripId) => _change(() async {
    final cover = await _db
        .from('trips')
        .select('cover_path')
        .eq('id', tripId)
        .maybeSingle();
    final receipts = await _db
        .from('expense_receipts')
        .select('storage_path')
        .eq('trip_id', tripId);
    await _expectRow(_db.from('trips').delete().eq('id', tripId).select('id'));
    await _removeFiles('receipts', [
      for (final r in receipts) r['storage_path'] as String,
    ]);
    if (cover?['cover_path'] != null) {
      await _removeFiles('trip-covers', [cover!['cover_path'] as String]);
    }
  });

  @override
  Future<void> leaveTrip(String tripId) =>
      _change(() => _rpc('leave_trip', {'p_trip_id': tripId}));

  // ------------------------------------------------------------ Members --

  @override
  Future<void> inviteMember({
    required String tripId,
    required String email,
    TripRole role = TripRole.member,
    String message = '',
  }) => _change(
    () => _rpc('invite_to_trip', {
      'p_trip_id': tripId,
      'p_email': email.trim(),
      'p_role': role.name,
      'p_message': message.trim(),
    }),
  );

  @override
  Future<void> respondToInvitation(
    TripMember invitation, {
    required bool accept,
  }) => _change(
    () => _rpc('respond_to_invitation', {
      'p_invitation_id': invitation.id,
      'p_accept': accept,
    }),
  );

  @override
  Future<void> revokeInvitation(TripMember invitation) => _change(
    () => _rpc('revoke_invitation', {'p_invitation_id': invitation.id}),
  );

  @override
  Future<void> requestToJoin(String tripId, String message) => _change(
    () => _rpc('request_to_join', {
      'p_trip_id': tripId,
      'p_message': message.trim(),
    }),
  );

  @override
  Future<void> cancelJoinRequest(TripMember request) =>
      _change(() => _rpc('cancel_join_request', {'p_request_id': request.id}));

  @override
  Future<void> reviewJoinRequest(TripMember request, {required bool approve}) =>
      _change(
        () => _rpc('review_join_request', {
          'p_request_id': request.id,
          'p_approve': approve,
        }),
      );

  // ---------------------------------------------- Audience (Custom tours) --

  @override
  Future<void> addAudience(String tripId, String email) => _change(
    () => _rpc('add_trip_audience', {
      'p_trip_id': tripId,
      'p_email': email.trim(),
    }),
  );

  @override
  Future<void> removeAudience(AudienceEntry entry) =>
      _change(() => _rpc('remove_trip_audience', {'p_audience_id': entry.id}));

  // ----------------------------------------------------------- Bookings --

  @override
  Future<TourBooking> submitBooking(BookingRequest r) async {
    final row = await _change(
      () => _rpcRow('book_tour', {
        'p_trip_id': r.tripId,
        'p_full_name': r.fullName.trim(),
        'p_phone': r.phone.trim(),
        'p_email': r.email.trim(),
        'p_participants': r.participants,
        'p_preferred_date': dateString(r.preferredDate),
        'p_message': r.message.trim(),
        'p_client_token': r.clientToken,
      }),
    );
    return bookingFromRow(row);
  }

  @override
  Future<void> cancelBooking(TourBooking booking) =>
      _change(() => _rpc('cancel_booking', {'p_booking_id': booking.id}));

  @override
  Future<void> reviewBooking(
    TourBooking booking,
    BookingStatus status, {
    String note = '',
  }) => _change(
    () => _rpc('review_booking', {
      'p_booking_id': booking.id,
      'p_status': status.name,
      'p_note': note.trim(),
    }),
  );

  @override
  Future<void> changeMemberRole(TripMember member, TripRole role) => _change(
    () => role == TripRole.owner
        ? _rpc('transfer_trip_ownership', {
            'p_trip_id': member.tripId,
            'p_new_owner_id': member.userId,
          })
        : _rpc('change_member_role', {
            'p_trip_id': member.tripId,
            'p_user_id': member.userId,
            'p_role': role.name,
          }),
  );

  @override
  Future<void> removeMember(TripMember member) => _change(
    () => switch (member.status) {
      MembershipStatus.invited => _rpc('revoke_invitation', {
        'p_invitation_id': member.id,
      }),
      MembershipStatus.requested => _rpc('review_join_request', {
        'p_request_id': member.id,
        'p_approve': false,
      }),
      _ => _rpc('remove_trip_member', {
        'p_trip_id': member.tripId,
        'p_user_id': member.userId,
      }),
    },
  );

  // ---------------------------------------------------------- Itinerary --

  void _checkSameDay(DateTime start, DateTime? end) {
    if (end == null) return;
    if (dateString(end) != dateString(start)) {
      throw const BackendFailure(
        'An activity must end on the same day it starts. Add a separate '
        'activity for the next day.',
      );
    }
    if (end.isBefore(start)) {
      throw const BackendFailure('The end time must be after the start time.');
    }
  }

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
  }) {
    _checkSameDay(startsAt, endsAt);
    return _change(() async {
      final row = await _rpcRow('add_itinerary_activity', {
        'p_trip_id': tripId,
        'p_date': dateString(startsAt),
        'p_title': title.trim(),
        'p_activity_type': type.name,
        'p_location': location.trim(),
        'p_start_time': timeString(startsAt),
        'p_end_time': endsAt == null ? null : timeString(endsAt),
        'p_notes': notes.trim(),
        'p_estimated_cost': moneyString(estimatedCostCents),
      });
      return row['id'] as String;
    });
  }

  @override
  Future<void> updateActivity(ItineraryItem item) {
    _checkSameDay(item.startsAt, item.endsAt);
    return _change(() async {
      final date = dateString(item.startsAt);
      var day = await _db
          .from('itinerary_days')
          .select('id')
          .eq('trip_id', item.tripId)
          .eq('day_date', date)
          .maybeSingle();
      day ??= await _db
          .from('itinerary_days')
          .insert({'trip_id': item.tripId, 'day_date': date})
          .select('id')
          .single();
      await _expectRow(
        _db
            .from('itinerary_activities')
            .update({
              'day_id': day['id'],
              'title': item.title.trim(),
              'activity_type': item.type.name,
              'location': item.location.trim(),
              'start_time': timeString(item.startsAt),
              'end_time': item.endsAt == null ? null : timeString(item.endsAt!),
              'notes': item.notes.trim(),
              'estimated_cost': moneyString(item.estimatedCostCents),
            })
            .eq('id', item.id)
            .select('id'),
      );
    });
  }

  @override
  Future<void> deleteActivity(String id) => _change(
    () => _expectRow(
      _db.from('itinerary_activities').delete().eq('id', id).select('id'),
    ),
  );

  // ----------------------------------------------------------- Expenses --

  /// The split input the database expects. The server recalculates and
  /// validates every share; these values are only the user's choices.
  List<Map<String, dynamic>> _splitsPayload(
    SplitMethod method,
    Map<String, int> shares,
    Map<String, double> percents,
  ) => switch (method) {
    SplitMethod.equal => [
      for (final id in shares.keys) {'user_id': id},
    ],
    SplitMethod.custom => [
      for (final e in shares.entries)
        {'user_id': e.key, 'amount': moneyString(e.value)},
    ],
    SplitMethod.percentage => [
      for (final e in percents.entries)
        {'user_id': e.key, 'percent': e.value.toStringAsFixed(3)},
    ],
  };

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
    final id = await _change(() async {
      final row = await _rpcRow('create_expense', {
        'p_trip_id': tripId,
        'p_title': title.trim(),
        'p_amount': moneyString(amountCents),
        'p_paid_by': paidBy,
        'p_expense_date': dateString(date),
        'p_split_method': splitMethod.name,
        'p_splits': _splitsPayload(splitMethod, shares, percents),
        'p_category': category.name,
        'p_notes': notes.trim(),
      });
      return row['id'] as String;
    });
    if (receiptPath != null && !isRemoteImage(receiptPath)) {
      try {
        await _addReceipt(tripId, id, receiptPath);
        await refresh();
      } catch (e) {
        throw PartialFailure(
          id,
          'Expense saved, but the receipt could not be uploaded: '
          '${BackendFailure.from(e).message}',
          cause: e,
        );
      }
    }
    return id;
  }

  Future<void> _addReceipt(
    String tripId,
    String expenseId,
    String localFile,
  ) async {
    final stored = await _upload(
      'receipts',
      '$tripId/$expenseId/${_stamp()}',
      localFile,
    );
    final path = stored.path;
    // In a browser the picked file is a blob: address with no useful name.
    final segments = Uri.tryParse(localFile)?.pathSegments ?? const [];
    final picked = segments.isEmpty ? '' : segments.last;
    final name = picked.contains('.')
        ? picked
        : 'receipt.${path.split('.').last}';
    try {
      await _db.from('expense_receipts').insert({
        'expense_id': expenseId,
        'trip_id': tripId,
        'storage_path': path,
        'file_name': name.length > 200 ? name.substring(0, 200) : name,
        'content_type': stored.contentType,
        'size_bytes': stored.size,
      });
    } catch (_) {
      await _removeFiles('receipts', [path]);
      rethrow;
    }
  }

  Future<void> _deleteReceipts(String expenseId) async {
    final rows = await _db
        .from('expense_receipts')
        .delete()
        .eq('expense_id', expenseId)
        .select('storage_path');
    await _removeFiles('receipts', [
      for (final r in rows) r['storage_path'] as String,
    ]);
  }

  @override
  Future<void> updateExpense(
    Expense expense, {
    Map<String, double> percents = const {},
  }) => _change(() async {
    await _rpc('update_expense', {
      'p_expense_id': expense.id,
      'p_title': expense.title.trim(),
      'p_amount': moneyString(expense.amountCents),
      'p_paid_by': expense.paidBy,
      'p_expense_date': dateString(expense.date),
      'p_split_method': expense.splitMethod.name,
      'p_splits': _splitsPayload(
        expense.splitMethod,
        expense.shares,
        percents.isEmpty ? expense.percents : percents,
      ),
      'p_category': expense.category.name,
      'p_notes': expense.notes.trim(),
    });
    final receipt = expense.receiptPath;
    if (receipt == null) {
      await _deleteReceipts(expense.id);
    } else if (!isRemoteImage(receipt)) {
      await _deleteReceipts(expense.id);
      await _addReceipt(expense.tripId, expense.id, receipt);
    }
  });

  @override
  Future<void> deleteExpense(String id) => _change(() async {
    final receipts = await _db
        .from('expense_receipts')
        .select('storage_path')
        .eq('expense_id', id);
    await _rpc('delete_expense', {'p_expense_id': id});
    await _removeFiles('receipts', [
      for (final r in receipts) r['storage_path'] as String,
    ]);
  });

  // -------------------------------------------------------- Settlements --

  @override
  Future<String> recordSettlement({
    required String tripId,
    required String fromUserId,
    required String toUserId,
    required int amountCents,
    required String method,
    String note = '',
  }) => _change(() async {
    final row = await _rpcRow('record_settlement', {
      'p_trip_id': tripId,
      'p_from': fromUserId,
      'p_to': toUserId,
      'p_amount': moneyString(amountCents),
      'p_method': settlementMethodToDb(method),
      'p_note': note.trim(),
    });
    return row['id'] as String;
  });

  @override
  Future<void> respondToSettlement(String id, {required bool confirm}) =>
      _change(
        () => _rpc('respond_to_settlement', {
          'p_settlement_id': id,
          'p_confirm': confirm,
        }),
      );

  // ------------------------------------------------------ Notifications --
  // Updated in the cache straight away (they are the user's own rows), then
  // saved. On failure the cache is reloaded from the server.

  Future<void> _notificationChange(
    void Function(NotificationsNotifier n) local,
    Future<void> Function() remote,
  ) async {
    local(_ref.read(notificationsProvider.notifier));
    try {
      await remote().timeout(_timeout);
    } catch (e) {
      unawaited(refresh());
      throw BackendFailure.from(e);
    }
  }

  @override
  Future<void> markNotificationRead(String id, {bool read = true}) =>
      _notificationChange(
        (n) => n.markRead(id, read),
        () => _db
            .from('notifications')
            .update({
              'read_at': read ? DateTime.now().toUtc().toIso8601String() : null,
            })
            .eq('id', id),
      );

  @override
  Future<void> markAllNotificationsRead() => _notificationChange(
    (n) => n.markAllRead(),
    () => _rpc('mark_all_notifications_read', {}),
  );

  @override
  Future<void> deleteNotification(String id) => _notificationChange(
    (n) => n.delete(id),
    () => _db.from('notifications').delete().eq('id', id),
  );

  @override
  Future<void> clearNotifications() => _notificationChange(
    (n) => n.clearAll(),
    () => _db.from('notifications').delete().eq('user_id', _uid),
  );

  // --------------------------------------------------------- Group chat --

  @override
  Future<void> loadMessages(String tripId) async {
    final List<DbRow> rows;
    try {
      rows =
          ((await _db
                      .from('trip_messages')
                      .select()
                      .eq('trip_id', tripId)
                      .order('created_at', ascending: false)
                      .limit(300)
                      .timeout(_timeout))
                  as List)
              .cast<DbRow>();
    } catch (e) {
      throw BackendFailure.from(e);
    }
    if (!_ref.mounted) return;
    _ref.read(chatMessagesProvider.notifier).replaceTrip(tripId, [
      for (final r in rows) chatMessageFromRow(r),
    ]);
    await _loadMissingProfiles(rows.map((r) => r['sender_id'] as String?));
  }

  /// Names and photos for senders not loaded yet (e.g. a member who just
  /// joined). RLS lets members read each other's profiles.
  Future<void> _loadMissingProfiles(Iterable<String?> ids) async {
    final known = {for (final u in _ref.read(usersProvider)) u.id};
    final missing = {
      for (final id in ids)
        if (id != null && !known.contains(id)) id,
    };
    if (missing.isEmpty) return;
    try {
      final rows =
          ((await _db
                      .from('profiles')
                      .select()
                      .inFilter('id', missing.toList()))
                  as List)
              .cast<DbRow>();
      final urls = await _signed('avatars', {
        for (final p in rows)
          if (p['avatar_path'] != null) p['avatar_path'] as String,
      });
      if (!_ref.mounted) return;
      final users = _ref.read(usersProvider.notifier);
      for (final p in rows) {
        users.upsert(userFromRow(p, avatarUrl: urls[p['avatar_path']]));
      }
    } catch (e) {
      debugPrint('TripMate: could not load sender profiles: ${e.runtimeType}');
    }
  }

  @override
  Future<void> sendMessage(String tripId, String body) async {
    final text = body.trim();
    if (text.isEmpty) throw const BackendFailure('Type a message first.');
    final Map<String, dynamic> row;
    try {
      row = await _rpcRow('send_trip_message', {
        'p_trip_id': tripId,
        'p_body': text,
        'p_client_token': newClientToken(),
      }).timeout(_timeout);
    } catch (e) {
      throw BackendFailure.from(e);
    }
    if (!_ref.mounted) return;
    _ref.read(chatMessagesProvider.notifier).upsert(chatMessageFromRow(row));
  }

  @override
  Future<void> markChatRead(String tripId) async {
    _ref.read(chatUnreadProvider.notifier).markRead(tripId);
    final notes = _ref.read(notificationsProvider.notifier);
    for (final n in _ref.read(notificationsProvider)) {
      if (n.tripId == tripId &&
          n.type == NotificationType.message &&
          !n.isRead) {
        notes.markRead(n.id, true);
      }
    }
    try {
      await _rpc('mark_trip_chat_read', {'p_trip_id': tripId});
    } catch (e) {
      // Not worth an error message: the count is corrected next sync.
      debugPrint('TripMate: could not mark chat read: ${e.runtimeType}');
    }
  }

  @override
  void Function() watchMessages(String tripId) {
    // Supabase Realtime delivers a new row only to subscribers that the
    // trip_messages RLS policy lets read it (active members).
    final channel = _db
        .channel('trip-chat-$tripId-${DateTime.now().microsecondsSinceEpoch}')
        .onPostgresChanges(
          event: PostgresChangeEvent.insert,
          schema: 'public',
          table: 'trip_messages',
          filter: PostgresChangeFilter(
            type: PostgresChangeFilterType.eq,
            column: 'trip_id',
            value: tripId,
          ),
          callback: (payload) {
            if (!_ref.mounted) return;
            final row = payload.newRecord;
            if (row.isEmpty) return;
            _ref
                .read(chatMessagesProvider.notifier)
                .upsert(chatMessageFromRow(row));
            unawaited(_loadMissingProfiles([row['sender_id'] as String?]));
          },
        )
        .subscribe();
    return () => unawaited(_db.removeChannel(channel));
  }
}
