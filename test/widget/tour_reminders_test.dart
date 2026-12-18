// Automatic tour reminders in the app: the server creates them (see
// supabase/tests/database/13_tour_reminders.test.sql); here we check they
// are read from the database correctly, listed with the other
// notifications, counted as unread, and open their trip when tapped.
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:tripmate/app/routes.dart';
import 'package:tripmate/core/services/preferences.dart';
import 'package:tripmate/data/backend/mappers.dart';
import 'package:tripmate/data/models/app_notification.dart';
import 'package:tripmate/data/repositories/repositories.dart';
import 'package:tripmate/data/repositories/selectors.dart';
import 'package:tripmate/features/notifications/notification_details_screen.dart';
import 'package:tripmate/features/notifications/notifications_screen.dart';
import 'package:tripmate/features/trips/trip_workspace_screen.dart';

import 'interactions_test.dart' show Harness, start, finish;

AppNotification reminder({
  required String id,
  required String? tripId,
  required String title,
  bool isRead = false,
}) => AppNotification(
  id: id,
  type: NotificationType.reminder,
  title: title,
  body: 'Your tour is 3 days away! Start preparing for your adventure.',
  tripId: tripId,
  createdAt: DateTime.now(),
  isRead: isRead,
  kind: 'tour_reminder',
);

/// Adds [items] to the top of the user's notifications, as a sync would.
void deliver(Harness h, List<AppNotification> items) {
  final n = h.read(notificationsProvider.notifier);
  n.replaceAll([...items, ...h.read(notificationsProvider)]);
}

void main() {
  test('a reminder row from the database becomes a reminder', () {
    final n = notificationFromRow({
      'id': 'r1',
      'type': 'reminder',
      'title': '3 Days Left for Your Tour!',
      'body': 'Your tour is 3 days away! Start preparing for your adventure.',
      'trip_id': 'trip-1',
      'actor_id': null,
      'read_at': null,
      'created_at': '2026-12-20T18:05:00Z',
      'data': {
        'kind': 'tour_reminder',
        'reminder_type': '3_days',
        'days_before': 3,
        'start_date': '2026-12-24',
        'timezone': 'Asia/Dhaka',
      },
    });
    expect(n.type, NotificationType.reminder);
    expect(n.kind, 'tour_reminder');
    expect(n.tripId, 'trip-1');
    expect(n.isRead, isFalse);
    expect(n.type.label, 'Reminders');
  });

  test('trip reminders are on by default', () {
    expect(NotificationPrefsNotifier.defaults['reminders'], isTrue);
  });

  testWidgets('13/14. tapping a reminder opens its trip and marks it read', (
    tester,
  ) async {
    final h = await start(tester);
    final before = h.read(unreadNotificationCountProvider);
    final trip = h.read(tripsProvider).firstWhere((t) => t.id == 't2');

    deliver(h, [
      reminder(
        id: 'rem-3',
        tripId: trip.id,
        title: '3 Days Left for Your Tour!',
      ),
    ]);
    await h.go(AppRoutes.notifications);
    expect(
      h.read(unreadNotificationCountProvider),
      before + 1,
      reason: 'a new reminder counts as unread',
    );
    expect(find.text('3 Days Left for Your Tour!'), findsOneWidget);

    await tester.tap(find.text('3 Days Left for Your Tour!'));
    await h.settle();

    final screen = tester.widget<TripWorkspaceScreen>(
      find.byType(TripWorkspaceScreen),
    );
    expect(screen.tripId, trip.id, reason: 'it opens the right trip');
    expect(find.byType(NotificationDetailsScreen), findsNothing);
    expect(
      h.read(notificationsProvider).firstWhere((n) => n.id == 'rem-3').isRead,
      isTrue,
    );
    expect(h.read(unreadNotificationCountProvider), before);
    await finish(h);
  });

  testWidgets('14. unread count follows reminders; filter shows them', (
    tester,
  ) async {
    final h = await start(tester);
    final before = h.read(unreadNotificationCountProvider);
    deliver(h, [
      reminder(id: 'rem-1', tripId: 't2', title: 'Your Tour Is Tomorrow!'),
      reminder(id: 'rem-2', tripId: 't2', title: '2 Days Left for Your Tour!'),
      reminder(
        id: 'rem-3',
        tripId: 't2',
        title: '3 Days Left for Your Tour!',
        isRead: true,
      ),
    ]);
    await h.go(AppRoutes.notifications);
    expect(h.read(unreadNotificationCountProvider), before + 2);

    // The Reminders filter lists only reminders.
    final chips = find.byWidgetPredicate(
      (w) => w is Scrollable && w.axisDirection == AxisDirection.right,
    );
    await tester.scrollUntilVisible(
      find.text('Reminders'),
      200,
      scrollable: chips.first,
    );
    await tester.tap(find.text('Reminders'));
    await h.settle(600);
    expect(find.text('Your Tour Is Tomorrow!'), findsOneWidget);
    expect(find.text('2 Days Left for Your Tour!'), findsOneWidget);
    expect(find.text('3 Days Left for Your Tour!'), findsOneWidget);
    expect(find.byType(NotificationsScreen), findsOneWidget);
    expect(find.text('New join request'), findsNothing, reason: 'filtered out');
    final shown = h
        .read(notificationsProvider)
        .where((n) => n.type == NotificationType.reminder);
    expect(shown, hasLength(3));

    // "Mark all read" clears them along with everything else.
    await tester.tap(find.text('Mark all read'));
    await h.settle(600);
    expect(h.read(unreadNotificationCountProvider), 0);
    await finish(h);
  });

  testWidgets('a reminder whose trip is gone opens its details instead', (
    tester,
  ) async {
    final h = await start(tester);
    deliver(h, [
      reminder(
        id: 'rem-x',
        tripId: 'no-such-trip',
        title: 'Your Tour Is Tomorrow!',
      ),
    ]);
    await h.go(AppRoutes.notifications);
    await tester.tap(find.text('Your Tour Is Tomorrow!'));
    await h.settle();
    expect(find.byType(NotificationDetailsScreen), findsOneWidget);
    expect(find.byType(TripWorkspaceScreen), findsNothing);
    await finish(h);
  });

  testWidgets('reminder details offer "Open trip"', (tester) async {
    final h = await start(tester);
    deliver(h, [
      reminder(id: 'rem-d', tripId: 't2', title: '2 Days Left for Your Tour!'),
    ]);
    await h.push(AppRoutes.notification('rem-d'));
    expect(find.byType(NotificationDetailsScreen), findsOneWidget);
    expect(find.text('Reminders'), findsOneWidget, reason: 'app bar title');
    await h.reveal(find.text('Open trip'));
    await tester.tap(find.text('Open trip'));
    await h.settle();
    expect(
      tester
          .widget<TripWorkspaceScreen>(find.byType(TripWorkspaceScreen))
          .tripId,
      't2',
    );
    await finish(h);
  });
}
