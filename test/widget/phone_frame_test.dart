// The phone frame shown around the app on wide web windows. The app inside
// is laid out at the phone's own screen size, unchanged; narrow windows
// (a phone's browser) and the Android app show the app full-screen.
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:tripmate/app/phone_frame.dart';
import 'package:tripmate/features/home/home_screen.dart';
import 'package:tripmate/features/notifications/notifications_screen.dart';

import 'interactions_test.dart' show start, finish;

final frame = find.byKey(const Key('phone-frame'));
final screen = find.byKey(const Key('phone-screen'));

void main() {
  setUp(() => PhoneFrame.debugForceEnabled = true);
  tearDown(() => PhoneFrame.debugForceEnabled = null);

  // Window sizes in logical pixels (physical = logical × ratio 1).
  const sizes = {
    'desktop 1440×900': Size(1440, 900),
    'desktop 1920×1080': Size(1920, 1080),
    'tablet portrait 820×1180': Size(820, 1180),
    'tablet landscape 1180×820': Size(1180, 820),
  };

  for (final MapEntry(key: name, value: size) in sizes.entries) {
    for (final dark in [false, true]) {
      testWidgets('$name ${dark ? 'dark' : 'light'}: app inside the phone', (
        tester,
      ) async {
        final h = await start(tester, size: size, ratio: 1, dark: dark);
        expect(frame, findsOneWidget);
        expect(find.byType(HomeScreen), findsOneWidget);

        // The app sees a phone-sized screen, whatever the window size.
        final ctx = tester.element(find.byType(HomeScreen));
        expect(MediaQuery.sizeOf(ctx), PhoneFrame.screenSize);

        // The whole phone fits in the window, centred, not stretched.
        final r = tester.getRect(screen);
        expect(r.width / r.height, closeTo(412 / 915, 0.0005));
        // Laid out at exactly the phone size (then only scaled).
        expect(tester.getSize(screen), PhoneFrame.screenSize);
        expect(r.top, greaterThanOrEqualTo(0));
        expect(r.bottom, lessThanOrEqualTo(size.height));
        expect(r.left, greaterThan(0));
        expect(r.right, lessThan(size.width));
        expect(r.center.dx, closeTo(size.width / 2, 4));

        // Taps still work inside the scaled phone.
        await tester.tap(find.byTooltip('Notifications'));
        await h.settle();
        expect(find.byType(NotificationsScreen), findsOneWidget);
        await finish(h);
      });
    }
  }

  for (final size in [const Size(390, 844), const Size(360, 740)]) {
    testWidgets(
      'phone browser ${size.width.toInt()}px: full screen, no frame',
      (tester) async {
        final h = await start(tester, size: size, ratio: 1);
        expect(frame, findsNothing);
        final ctx = tester.element(find.byType(HomeScreen));
        expect(MediaQuery.sizeOf(ctx), size);
        await finish(h);
      },
    );
  }

  testWidgets('Android app (not web): no frame', (tester) async {
    PhoneFrame.debugForceEnabled = null; // tests are not web
    final h = await start(tester, size: const Size(1440, 900), ratio: 1);
    expect(frame, findsNothing);
    await finish(h);
  });
}
