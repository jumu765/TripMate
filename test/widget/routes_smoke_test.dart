import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:tripmate/app/app.dart';
import 'package:tripmate/app/not_found_screen.dart';
import 'package:tripmate/app/router.dart';
import 'package:tripmate/app/routes.dart';
import 'package:tripmate/core/services/preferences.dart';

/// Opens every route as the signed-in demo user and checks that each screen
/// builds without throwing (including layout overflows) and is not the
/// "not found" fallback.
void main() {
  final routes = <String>[
    AppRoutes.home,
    AppRoutes.explore,
    AppRoutes.trips,
    AppRoutes.expenses,
    AppRoutes.profile,
    AppRoutes.profileSetup,
    AppRoutes.exploreTrip('t6'),
    AppRoutes.createTrip,
    AppRoutes.invitations,
    for (final tab in [
      'overview',
      'itinerary',
      'members',
      'expenses',
      'settlements',
      'settings',
    ])
      AppRoutes.trip('t1', tab: tab),
    AppRoutes.editTrip('t1'),
    AppRoutes.tripPermissions('t1'),
    AppRoutes.tripReport('t1'),
    AppRoutes.addActivity('t1'),
    AppRoutes.activity('t1', 'i1'),
    AppRoutes.editActivity('t1', 'i1'),
    AppRoutes.inviteMember('t1'),
    AppRoutes.joinRequests('t1'),
    AppRoutes.member('t1', 'm1'),
    AppRoutes.recordSettlement('t1'),
    AppRoutes.allExpenses,
    AppRoutes.tripExpenses('t1'),
    AppRoutes.analytics,
    AppRoutes.balances,
    AppRoutes.addExpense,
    AppRoutes.addExpenseFor('t1'),
    AppRoutes.expense('e1'),
    AppRoutes.editExpense('e1'),
    AppRoutes.settlement('s1'),
    AppRoutes.notifications,
    AppRoutes.notification('n1'),
    AppRoutes.editProfile,
    AppRoutes.settings,
    AppRoutes.notificationPrefs,
    AppRoutes.help,
    AppRoutes.about,
    AppRoutes.privacy,
    AppRoutes.terms,
    AppRoutes.admin,
  ];

  for (final dark in [false, true]) {
    for (final path in routes) {
      testWidgets('${dark ? 'dark' : 'light'} $path', (tester) async {
        tester.view.physicalSize = const Size(1080, 2340);
        tester.view.devicePixelRatio = 2.75;
        addTearDown(tester.view.reset);

        SharedPreferences.setMockInitialValues({
          PrefKeys.onboardingSeen: true,
          PrefKeys.rememberMe: true,
          PrefKeys.themeMode: dark ? 'dark' : 'light',
        });
        final sp = await SharedPreferences.getInstance();
        final container = ProviderContainer(
          overrides: [sharedPreferencesProvider.overrideWithValue(sp)],
        );
        addTearDown(container.dispose);

        await tester.pumpWidget(
          UncontrolledProviderScope(
            container: container,
            child: const TripMateApp(useGoogleFonts: false),
          ),
        );
        final GoRouter router = container.read(routerProvider);
        router.go(path);
        await tester.pump();
        await tester.pump(const Duration(seconds: 2));

        expect(tester.takeException(), isNull, reason: path);
        expect(find.byType(NotFoundScreen), findsNothing, reason: path);

        // Unmount so pending timers (splash, simulated loading) are cleared.
        await tester.pumpWidget(const SizedBox());
        await tester.pump(const Duration(seconds: 2));
      });
    }
  }
}
