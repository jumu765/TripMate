// Home header branding: the TripMate logo, name and tagline replace the
// personalised avatar / date / greeting; the notification bell, its unread
// badge and the featured destinations banner are unchanged.
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:tripmate/core/widgets/brand.dart';
import 'package:tripmate/core/widgets/user_avatar.dart';
import 'package:tripmate/data/repositories/selectors.dart';
import 'package:tripmate/features/destinations/widgets/destination_hero_carousel.dart';
import 'package:tripmate/features/home/home_screen.dart';
import 'package:tripmate/features/notifications/notifications_screen.dart';

import 'interactions_test.dart' show Harness, start, finish;

Finder key(String k) => find.byKey(Key(k));

final header = key('home-brand-header');
Finder inHeader(Finder f) => find.descendant(of: header, matching: f);

void expectBrandHeader(Harness h) {
  expect(find.byType(HomeScreen), findsOneWidget);
  expect(header, findsOneWidget);
  expect(inHeader(find.byType(TripMateLogo)), findsOneWidget);
  expect(inHeader(find.text('TripMate', findRichText: true)), findsOneWidget);
  expect(inHeader(find.text('Explore. Connect. Travel.')), findsOneWidget);
  // No personal greeting, date or initials avatar in the header.
  expect(
    find.textContaining(RegExp('Good (morning|afternoon|evening)')),
    findsNothing,
  );
  expect(inHeader(find.byType(UserAvatar)), findsNothing);
  // The bell stays on the right of the brand.
  final bell = inHeader(find.byTooltip('Notifications'));
  expect(bell, findsOneWidget);
  expect(
    h.tester.getCenter(bell).dx,
    greaterThan(h.tester.getCenter(inHeader(find.byType(TripMateLogo))).dx),
  );
  // The featured destinations banner is still the first section below.
  expect(find.byType(DestinationHeroCarousel), findsOneWidget);
}

void main() {
  testWidgets(
    'signed in: brand header, unread badge, bell opens notifications',
    (tester) async {
      final h = await start(tester);
      expectBrandHeader(h);

      final unread = h.read(unreadNotificationCountProvider);
      expect(unread, greaterThan(0), reason: 'demo data has unread items');
      final badge = tester.widget<Badge>(inHeader(find.byType(Badge)));
      expect(badge.isLabelVisible, isTrue);
      expect(inHeader(find.text('$unread')), findsOneWidget);

      await tester.tap(inHeader(find.byTooltip('Notifications')));
      await h.settle();
      expect(find.byType(NotificationsScreen), findsOneWidget);
      await finish(h);
    },
  );

  testWidgets('signed in, dark theme: brand header renders', (tester) async {
    final h = await start(tester, dark: true);
    expectBrandHeader(h);
    // "Trip" follows the theme's text colour, so it stays readable.
    final ctx = tester.element(header);
    expect(Theme.of(ctx).brightness, Brightness.dark);
    await finish(h);
  });

  for (final width in [320.0, 360.0]) {
    for (final dark in [false, true]) {
      testWidgets(
        'narrow ${width.toInt()}px ${dark ? 'dark' : 'light'}: no overflow',
        (tester) async {
          final h = await start(
            tester,
            dark: dark,
            size: Size(width * 2.75, 640 * 2.75),
          );
          expectBrandHeader(h);
          // Everything in the header fits inside the screen.
          final right = tester.getRect(header).right;
          expect(right, lessThanOrEqualTo(width));
          await finish(h); // fails on any overflow error
        },
      );
    }
  }

  testWidgets('guest: brand header with Log in / Sign up, no bell', (
    tester,
  ) async {
    final h = await start(tester, signedIn: false, size: const Size(880, 1760));
    expect(find.byType(HomeScreen), findsOneWidget);
    expect(key('guest-header'), findsOneWidget);
    expect(header, findsNothing);
    expect(
      find.descendant(
        of: key('guest-header'),
        matching: find.byType(TripMateLogo),
      ),
      findsOneWidget,
    );
    expect(
      find.textContaining(RegExp('Good (morning|afternoon|evening)')),
      findsNothing,
    );
    expect(find.byType(DestinationHeroCarousel), findsOneWidget);
    await finish(h);
  });
}
