// Conversions between Supabase rows and the app's models.
//
// Money: the app stores whole paisa (int); the database stores NUMERIC(12,2)
// taka. Conversions go through decimal strings so no floating-point error
// can creep in.

import '../models/chat_message.dart';
import '../models/app_notification.dart';
import '../models/app_user.dart';
import '../models/booking.dart';
import '../models/expense.dart';
import '../models/itinerary_item.dart';
import '../models/settlement.dart';
import '../models/trip.dart';
import '../models/trip_member.dart';

typedef DbRow = Map<String, dynamic>;

/// Paisa from a NUMERIC value (number or string) such as `19549.75`.
int paisaFrom(Object? value) {
  if (value == null) return 0;
  var text = value is num ? value.toStringAsFixed(2) : value.toString().trim();
  final negative = text.startsWith('-');
  if (negative) text = text.substring(1);
  final parts = text.split('.');
  final whole = int.parse(parts[0].isEmpty ? '0' : parts[0]);
  var fraction = parts.length > 1 ? parts[1] : '';
  // Round half up beyond two decimals (the database never sends more).
  var paisa = whole * 100;
  if (fraction.length > 2) {
    final round = int.parse(fraction[2]) >= 5 ? 1 : 0;
    fraction = fraction.substring(0, 2);
    paisa += round;
  }
  paisa += int.parse(fraction.padRight(2, '0'));
  return negative ? -paisa : paisa;
}

/// Exact 2-decimal string for [paisa], e.g. 1234567 -> "12345.67".
String moneyString(int paisa) {
  final sign = paisa < 0 ? '-' : '';
  final abs = paisa.abs();
  return '$sign${abs ~/ 100}.${(abs % 100).toString().padLeft(2, '0')}';
}

DateTime dateFrom(String value) {
  final p = value.split('-').map(int.parse).toList();
  return DateTime(p[0], p[1], p[2]);
}

String dateString(DateTime d) =>
    '${d.year.toString().padLeft(4, '0')}-'
    '${d.month.toString().padLeft(2, '0')}-'
    '${d.day.toString().padLeft(2, '0')}';

String timeString(DateTime d) =>
    '${d.hour.toString().padLeft(2, '0')}:'
    '${d.minute.toString().padLeft(2, '0')}';

DateTime _at(DateTime day, String? time) {
  if (time == null) return day;
  final p = time.split(':').map(int.parse).toList();
  return DateTime(day.year, day.month, day.day, p[0], p[1]);
}

DateTime timestampFrom(Object? value) =>
    DateTime.parse(value! as String).toLocal();

DateTime? timestampOrNull(Object? value) =>
    value == null ? null : timestampFrom(value);

// ----------------------------------------------------------------- Enums --

String visibilityToDb(TripVisibility v) => switch (v) {
  TripVisibility.public => 'public',
  TripVisibility.private => 'private',
  TripVisibility.custom => 'custom',
};

TripVisibility visibilityFromDb(String v) => switch (v) {
  'public' => TripVisibility.public,
  'custom' => TripVisibility.custom,
  // 'invite_only' (older trips) has the same access rules as private.
  _ => TripVisibility.private,
};

T _byName<T extends Enum>(List<T> values, Object? name, T fallback) {
  for (final v in values) {
    if (v.name == name) return v;
  }
  return fallback;
}

TripCategory categoryFromDb(Object? v) =>
    _byName(TripCategory.values, v, TripCategory.city);
TripRole roleFromDb(Object? v) => _byName(TripRole.values, v, TripRole.member);
ActivityType activityTypeFromDb(Object? v) =>
    _byName(ActivityType.values, v, ActivityType.other);
ExpenseCategory expenseCategoryFromDb(Object? v) =>
    _byName(ExpenseCategory.values, v, ExpenseCategory.other);
SplitMethod splitMethodFromDb(Object? v) =>
    _byName(SplitMethod.values, v, SplitMethod.custom);
SettlementStatus settlementStatusFromDb(Object? v) =>
    _byName(SettlementStatus.values, v, SettlementStatus.pending);

/// Display names used by the UI, keyed by the database enum value.
const _settlementMethods = {
  'cash': 'Cash',
  'bkash': 'bKash',
  'nagad': 'Nagad',
  'bank_transfer': 'Bank transfer',
  'other': 'Other',
};

String settlementMethodFromDb(Object? v) => _settlementMethods[v] ?? 'Other';

String settlementMethodToDb(String display) {
  for (final e in _settlementMethods.entries) {
    if (e.value.toLowerCase() == display.toLowerCase()) return e.key;
  }
  return 'other';
}

NotificationType notificationTypeFromDb(Object? v) => switch (v) {
  'invitation' => NotificationType.invitation,
  'join_request' => NotificationType.joinRequest,
  'member' => NotificationType.member,
  'expense' => NotificationType.expense,
  'itinerary' => NotificationType.itinerary,
  'settlement' => NotificationType.settlement,
  'message' => NotificationType.message,
  'reminder' => NotificationType.reminder,
  _ => NotificationType.system,
};

// ---------------------------------------------------------------- Models --

AppUser userFromRow(DbRow r, {String? avatarUrl}) => AppUser(
  id: r['id'] as String,
  name: r['full_name'] as String? ?? '',
  email: r['email'] as String? ?? '',
  phone: r['phone'] as String? ?? '',
  country: r['country'] as String? ?? '',
  bio: r['bio'] as String? ?? '',
  colorIndex: (r['color_index'] as num?)?.toInt() ?? 0,
  avatarPath: avatarUrl,
  isSystemAdmin: r['is_system_admin'] as bool? ?? false,
  joinedAt: timestampOrNull(r['created_at']) ?? DateTime.now(),
);

Trip tripFromRow(DbRow r, {String? coverUrl, int? memberCount}) => Trip(
  id: r['id'] as String,
  title: r['title'] as String,
  destination: r['destination'] as String,
  description: r['description'] as String? ?? '',
  ownerId: r['owner_id'] as String,
  startDate: dateFrom(r['start_date'] as String),
  endDate: dateFrom(r['end_date'] as String),
  budgetCents: paisaFrom(r['budget']),
  visibility: visibilityFromDb(r['visibility'] as String? ?? 'public'),
  category: categoryFromDb(r['category']),
  createdAt: timestampOrNull(r['created_at']) ?? DateTime.now(),
  coverStyle: (r['cover_style'] as num?)?.toInt() ?? 0,
  coverImagePath: coverUrl,
  isCancelled: r['cancelled_at'] != null,
  isArchived: r['archived_at'] != null,
  maxMembers: (r['max_members'] as num?)?.toInt() ?? 20,
  memberCountHint: memberCount,
  memberCanAddExpenses: r['member_can_add_expenses'] as bool? ?? true,
  memberCanEditOwnExpenses: r['member_can_edit_own_expenses'] as bool? ?? true,
  memberCanAddItinerary: r['member_can_add_itinerary'] as bool? ?? true,
  memberCanInvite: r['member_can_invite'] as bool? ?? false,
);

TripMember memberFromRow(DbRow r) => TripMember(
  id: r['id'] as String,
  tripId: r['trip_id'] as String,
  userId: r['user_id'] as String,
  role: roleFromDb(r['role']),
  status: MembershipStatus.active,
  createdAt: timestampFrom(r['created_at']),
  joinedAt: timestampOrNull(r['joined_at']),
  invitedBy: r['invited_by'] as String?,
);

/// Id used for people invited by an email address that has no account yet.
String emailInviteeId(String email) => 'email:${email.toLowerCase()}';

TripMember invitationFromRow(DbRow r) => TripMember(
  id: r['id'] as String,
  tripId: r['trip_id'] as String,
  userId:
      r['invited_user_id'] as String? ??
      emailInviteeId(r['invited_email'] as String),
  role: roleFromDb(r['role']),
  status: MembershipStatus.invited,
  createdAt: timestampFrom(r['created_at']),
  invitedBy: r['invited_by'] as String?,
  message: r['message'] as String? ?? '',
);

TripMember joinRequestFromRow(DbRow r) => TripMember(
  id: r['id'] as String,
  tripId: r['trip_id'] as String,
  userId: r['user_id'] as String,
  role: TripRole.member,
  status: MembershipStatus.requested,
  createdAt: timestampFrom(r['created_at']),
  message: r['message'] as String? ?? '',
);

ItineraryItem activityFromRow(DbRow r, DateTime day) => ItineraryItem(
  id: r['id'] as String,
  tripId: r['trip_id'] as String,
  title: r['title'] as String,
  location: r['location'] as String? ?? '',
  startsAt: _at(day, r['start_time'] as String?),
  endsAt: r['end_time'] == null ? null : _at(day, r['end_time'] as String),
  type: activityTypeFromDb(r['activity_type']),
  createdBy: r['created_by'] as String? ?? '',
  notes: r['notes'] as String? ?? '',
  estimatedCostCents: paisaFrom(r['estimated_cost']),
);

Expense expenseFromRow(DbRow r, {String? receiptUrl, String? receiptId}) {
  final splits = (r['expense_splits'] as List? ?? const []).cast<DbRow>();
  return Expense(
    id: r['id'] as String,
    tripId: r['trip_id'] as String,
    title: r['title'] as String,
    amountCents: paisaFrom(r['amount']),
    category: expenseCategoryFromDb(r['category']),
    paidBy: r['paid_by'] as String,
    date: dateFrom(r['expense_date'] as String),
    splitMethod: splitMethodFromDb(r['split_method']),
    shares: {
      for (final s in splits)
        s['user_id'] as String: paisaFrom(s['share_amount']),
    },
    percents: {
      for (final s in splits)
        if (s['share_percent'] != null)
          s['user_id'] as String: (s['share_percent'] as num).toDouble(),
    },
    createdBy: r['created_by'] as String? ?? '',
    notes: r['notes'] as String? ?? '',
    receiptPath: receiptUrl,
    receiptId: receiptId,
  );
}

Settlement settlementFromRow(DbRow r) => Settlement(
  id: r['id'] as String,
  tripId: r['trip_id'] as String,
  fromUserId: r['from_user_id'] as String,
  toUserId: r['to_user_id'] as String,
  amountCents: paisaFrom(r['amount']),
  status: settlementStatusFromDb(r['status']),
  recordedAt: timestampFrom(r['created_at']),
  recordedBy: r['recorded_by'] as String? ?? r['from_user_id'] as String,
  method: settlementMethodFromDb(r['method']),
  note: r['note'] as String? ?? '',
  resolvedAt: timestampOrNull(r['resolved_at']),
);

AppNotification notificationFromRow(DbRow r) => AppNotification(
  id: r['id'] as String,
  type: notificationTypeFromDb(r['type']),
  title: r['title'] as String,
  body: r['body'] as String? ?? '',
  createdAt: timestampFrom(r['created_at']),
  tripId: r['trip_id'] as String?,
  actorId: r['actor_id'] as String?,
  isRead: r['read_at'] != null,
  kind: switch (r['data']) {
    final Map<String, dynamic> d => d['kind'] as String?,
    _ => null,
  },
);

/// Content type for an upload, from the file name.
String? contentTypeFor(String path) {
  final ext = path.split('.').last.toLowerCase();
  return switch (ext) {
    'jpg' || 'jpeg' => 'image/jpeg',
    'png' => 'image/png',
    'webp' => 'image/webp',
    'heic' => 'image/heic',
    'pdf' => 'application/pdf',
    _ => null,
  };
}

TourBooking bookingFromRow(DbRow r) => TourBooking(
  id: r['id'] as String,
  tripId: r['trip_id'] as String,
  userId: r['user_id'] as String,
  fullName: r['full_name'] as String,
  phone: r['phone'] as String,
  email: r['email'] as String,
  participants: (r['participants'] as num).toInt(),
  preferredDate: dateFrom(r['preferred_date'] as String),
  message: (r['message'] as String?) ?? '',
  status: BookingStatus.parse(r['status']),
  responseNote: (r['response_note'] as String?) ?? '',
  createdAt: timestampFrom(r['created_at']),
  reviewedAt: r['reviewed_at'] == null ? null : timestampFrom(r['reviewed_at']),
);

AudienceEntry audienceFromRow(DbRow r) => AudienceEntry(
  id: r['id'] as String,
  tripId: r['trip_id'] as String,
  email: r['email'] as String,
  userId: r['user_id'] as String?,
  createdAt: timestampFrom(r['created_at']),
);

ChatMessage chatMessageFromRow(DbRow r) => ChatMessage(
  id: r['id'] as String,
  tripId: r['trip_id'] as String,
  senderId: r['sender_id'] as String?,
  body: r['body'] as String,
  createdAt: DateTime.parse(r['created_at'] as String).toLocal(),
);
