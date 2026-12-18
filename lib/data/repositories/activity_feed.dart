// DEMO MODE ONLY: adds local "activity" notifications when the user does
// something, so the notification centre reacts to demo actions.
//
// With Supabase these notifications are created by database triggers and
// delivered to the other trip members, so `SupabaseBackend` never calls
// these functions.

import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/utils/formatters.dart';
import '../models/app_notification.dart';
import '../models/expense.dart';
import '../models/itinerary_item.dart';
import '../models/settlement.dart';
import 'repositories.dart';
import 'selectors.dart';

void notifyItineraryAdded(Ref ref, ItineraryItem item) {
  ref
      .read(notificationsProvider.notifier)
      .push(
        type: NotificationType.itinerary,
        title: 'Itinerary updated',
        body:
            'You added "${item.title}" on ${Dates.weekday(item.startsAt)} '
            'at ${Dates.time(item.startsAt)}.',
        tripId: item.tripId,
        actorId: ref.read(currentUserIdProvider),
      );
}

void notifyExpenseAdded(Ref ref, Expense e) {
  ref
      .read(notificationsProvider.notifier)
      .push(
        type: NotificationType.expense,
        title: 'New expense: ${e.title}',
        body:
            'You added ${Money.format(e.amountCents)} split between '
            '${e.shares.length} people.',
        tripId: e.tripId,
        actorId: ref.read(currentUserIdProvider),
      );
}

void notifySettlementRecorded(Ref ref, Settlement s) {
  final from = ref.read(userByIdProvider(s.fromUserId))?.name ?? 'Someone';
  final to = ref.read(userByIdProvider(s.toUserId))?.name ?? 'someone';
  ref
      .read(notificationsProvider.notifier)
      .push(
        type: NotificationType.settlement,
        title: s.status == SettlementStatus.confirmed
            ? 'Payment recorded and confirmed'
            : 'Payment recorded',
        body:
            '$from → $to: ${Money.format(s.amountCents)} via ${s.method}. '
            '${s.status == SettlementStatus.pending ? 'Waiting for $to to confirm.' : ''}',
        tripId: s.tripId,
        actorId: ref.read(currentUserIdProvider),
      );
}

void notifyMemberInvited(Ref ref, String tripId, String userId) {
  final name = ref.read(userByIdProvider(userId))?.name ?? 'Someone';
  final trip = ref.read(tripByIdProvider(tripId))?.title ?? 'the trip';
  ref
      .read(notificationsProvider.notifier)
      .push(
        type: NotificationType.invitation,
        title: 'Invitation sent',
        body: 'You invited $name to $trip.',
        tripId: tripId,
        actorId: ref.read(currentUserIdProvider),
      );
}
