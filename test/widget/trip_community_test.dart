// Trip community in demo mode: approving bookings into membership, places,
// and the private group chat (tab, room, unread counts, member-only access).
//
// Demo data: the demo user u1 owns t1 (with members u2–u5) and t3 (a Custom
// tour with a pending 2-person booking b1 from u4). t2 is someone else's
// Public trip that u1 has not joined.
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:tripmate/app/routes.dart';
import 'package:tripmate/core/logic/booking_rules.dart';
import 'package:tripmate/data/models/booking.dart';
import 'package:tripmate/data/models/chat_message.dart';
import 'package:tripmate/data/repositories/repositories.dart';
import 'package:tripmate/data/repositories/selectors.dart';
import 'package:tripmate/features/chat/trip_chat_view.dart';
import 'package:tripmate/features/trips/trip_workspace_screen.dart';

import 'interactions_test.dart' show Harness, start, finish;

Finder key(String k) => find.byKey(Key(k));

Future<void> confirmBooking(Harness h, String id) async {
  await h.tap(key('booking-confirm-$id'));
  await h.settle(600);
  await h.tap(key('booking-note-submit'));
  await h.settle();
}

bool isActiveMember(Harness h, String tripId, String userId) => h
    .read(membersProvider)
    .any((m) => m.tripId == tripId && m.userId == userId && m.isActive);

void main() {
  group('Approvals', () {
    testWidgets('8/10. confirming a booking makes the traveller a member', (
      tester,
    ) async {
      final h = await start(tester);
      expect(isActiveMember(h, 't3', 'u4'), isFalse);
      final before = h.read(tripPlacesProvider('t3')).taken;
      await h.push(AppRoutes.tripBookings('t3'));
      await confirmBooking(h, 'b1');
      final b1 = h.read(bookingsProvider).firstWhere((b) => b.id == 'b1');
      expect(b1.status, BookingStatus.confirmed);
      expect(isActiveMember(h, 't3', 'u4'), isTrue);
      // A booking for 2 takes 2 places.
      expect(h.read(tripPlacesProvider('t3')).taken, before + 2);
      await finish(h);
    });

    testWidgets('9. rejecting a booking does not add the traveller', (
      tester,
    ) async {
      final h = await start(tester);
      await h.push(AppRoutes.tripBookings('t3'));
      await h.tap(key('booking-reject-b1'));
      await h.settle(600);
      await h.tap(key('booking-note-submit'));
      await h.settle();
      final b1 = h.read(bookingsProvider).firstWhere((b) => b.id == 'b1');
      expect(b1.status, BookingStatus.rejected);
      expect(isActiveMember(h, 't3', 'u4'), isFalse);
      await finish(h);
    });

    testWidgets('16. a booking larger than the places left is not confirmed', (
      tester,
    ) async {
      final h = await start(tester);
      // Only the owner's place is left free... none: max 2, owner + 1 more.
      final t3 = h.read(tripByIdProvider('t3'))!;
      h.read(tripsProvider.notifier).update(t3.copyWith(maxMembers: 2));
      expect(h.read(tripPlacesProvider('t3')).left, lessThan(2));
      await h.push(AppRoutes.tripBookings('t3'));
      await confirmBooking(h, 'b1');
      expect(find.textContaining('Not enough places left'), findsOneWidget);
      final b1 = h.read(bookingsProvider).firstWhere((b) => b.id == 'b1');
      expect(b1.status, BookingStatus.pending);
      expect(isActiveMember(h, 't3', 'u4'), isFalse);
      await finish(h);
    });

    test('places count each participant of a confirmed booking', () {
      expect(
        placesProblem(maxMembers: 10, taken: 9, participants: 2),
        'Only 1 place left on this tour',
      );
      expect(
        placesProblem(maxMembers: 10, taken: 10, participants: 1),
        'This tour is full',
      );
      expect(placesProblem(maxMembers: 10, taken: 8, participants: 2), isNull);
    });
  });

  group('Group chat', () {
    testWidgets('13. the Group Chat tab: empty, send, live messages', (
      tester,
    ) async {
      final h = await start(tester);
      await h.push(AppRoutes.trip('t1', tab: 'chat'));
      expect(find.text('Group Chat'), findsOneWidget);
      expect(key('chat-group-info'), findsOneWidget);
      final t1 = h.read(tripByIdProvider('t1'))!;
      expect(find.text(t1.title), findsWidgets);
      expect(key('chat-empty'), findsOneWidget);

      // Send is off until something is typed.
      expect(tester.widget<IconButton>(key('chat-send')).onPressed, isNull);
      await tester.enterText(key('chat-input'), '  Who brings the tent?  ');
      await h.settle(200);
      await h.tap(key('chat-send'));
      await h.settle(800);
      expect(find.text('Who brings the tent?'), findsOneWidget);
      expect(
        tester.widget<TextField>(key('chat-input')).controller!.text,
        isEmpty,
      );

      // A message from another member arrives (as Realtime delivers it).
      h
          .read(chatMessagesProvider.notifier)
          .upsert(
            ChatMessage(
              id: 'live-1',
              tripId: 't1',
              senderId: 'u2',
              body: 'I will!',
              createdAt: DateTime.now(),
            ),
          );
      await h.settle(600);
      expect(find.text('I will!'), findsOneWidget);
      final u2 = h.read(userByIdProvider('u2'))!;
      expect(find.text(u2.name), findsOneWidget);
      await finish(h);
    });

    testWidgets('group info: member list and trip details shortcut', (
      tester,
    ) async {
      final h = await start(tester);
      await h.push(AppRoutes.trip('t1', tab: 'chat'));
      final count = h.read(activeMembersProvider('t1')).length;
      await tester.tap(key('chat-members'));
      await h.settle(600);
      expect(find.text('Group members ($count)'), findsOneWidget);
      // Close the sheet by tapping the dimmed backdrop above it.
      await h.tester.tapAt(const Offset(200, 150));
      await h.settle(600);
      await tester.tap(key('chat-trip-details'));
      await h.settle(800);
      final tabs = tester.widget<TabBar>(find.byType(TabBar));
      expect(tabs.controller!.index, WorkspaceSection.overview.index);
      await finish(h);
    });

    testWidgets('11/12. people who are not members cannot open a chat', (
      tester,
    ) async {
      final h = await start(tester);
      // A trip the demo user can see but is not a member of.
      final other = h
          .read(tripsProvider)
          .firstWhere((t) => h.read(myRoleProvider(t.id)) == null)
          .id;
      await h.push(AppRoutes.tripChat(other));
      expect(find.text('Members only'), findsOneWidget);
      expect(key('chat-input'), findsNothing);
      await h.tester.pageBack();
      await h.settle(600);
      await h.push(AppRoutes.trip(other, tab: 'chat'));
      expect(find.text('Members only'), findsOneWidget);
      expect(find.text('Group Chat'), findsNothing);
      await finish(h);
    });

    testWidgets('My Trips opens the room; the unread count clears', (
      tester,
    ) async {
      final h = await start(tester);
      h.read(chatUnreadProvider.notifier).replaceAll({'t1': 3});
      await h.go(AppRoutes.trips);
      final shortcut = find.text('Group chat · 3 unread');
      await h.reveal(shortcut);
      expect(shortcut, findsOneWidget);
      await h.tap(shortcut);
      await h.settle(1000);
      expect(find.byType(TripChatScreen), findsOneWidget);
      expect(h.read(chatUnreadProvider)['t1'], isNull);
      await finish(h);
    });

    testWidgets('the Group Chat tab shows unread messages', (tester) async {
      final h = await start(tester);
      h.read(chatUnreadProvider.notifier).replaceAll({'t1': 2});
      await h.push(AppRoutes.trip('t1'));
      expect(key('chat-unread-badge'), findsOneWidget);
      expect(find.text('2'), findsWidgets);
      await finish(h);
    });

    testWidgets('15. leaving the trip closes the room', (tester) async {
      final h = await start(tester);
      await h.push(AppRoutes.tripChat('t1'));
      expect(key('chat-input'), findsOneWidget);
      // Removed (as the server would report on the next sync).
      final mine = h
          .read(membersProvider)
          .firstWhere((m) => m.tripId == 't1' && m.userId == 'u1');
      h.read(membersProvider.notifier).remove(mine.id);
      await h.settle(600);
      expect(find.text('Members only'), findsOneWidget);
      expect(key('chat-input'), findsNothing);
      await finish(h);
    });

    testWidgets('works in dark mode on a small phone', (tester) async {
      final h = await start(
        tester,
        dark: true,
        size: const Size(720, 1280),
        ratio: 2,
      );
      await h.push(AppRoutes.tripChat('t1'));
      await tester.enterText(key('chat-input'), 'A long message ' * 20);
      await h.tap(key('chat-send'));
      await h.settle(800);
      expect(tester.takeException(), isNull);
      await finish(h);
    });
  });
}
