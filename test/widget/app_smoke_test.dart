import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:tripmate/app/app.dart';
import 'package:tripmate/core/services/preferences.dart';
import 'package:material_ui/material_ui.dart';
import 'package:tripmate/features/auth/sign_in_screen.dart';
import 'package:tripmate/features/home/home_screen.dart';
import 'package:tripmate/features/onboarding/onboarding_screen.dart';

Future<void> pumpApp(WidgetTester tester, Map<String, Object> prefs) async {
  SharedPreferences.setMockInitialValues(prefs);
  final sp = await SharedPreferences.getInstance();
  await tester.pumpWidget(
    ProviderScope(
      overrides: [sharedPreferencesProvider.overrideWithValue(sp)],
      child: const TripMateApp(useGoogleFonts: false),
    ),
  );
}

void main() {
  testWidgets('first launch goes from splash to onboarding', (tester) async {
    await pumpApp(tester, {});
    await tester.pump(const Duration(seconds: 2));
    await tester.pump(const Duration(milliseconds: 600));
    expect(find.byType(OnboardingScreen), findsOneWidget);
    expect(find.text('Discover and organise trips'), findsOneWidget);
  });

  testWidgets('returning signed-out user browses Home as a guest', (
    tester,
  ) async {
    await pumpApp(tester, {PrefKeys.onboardingSeen: true});
    await tester.pump(const Duration(seconds: 2));
    await tester.pump(const Duration(milliseconds: 600));
    // No forced sign-in: Home opens with Log in / Sign up in the header.
    expect(find.byType(HomeScreen), findsOneWidget);
    expect(find.byType(SignInScreen), findsNothing);
    expect(find.byKey(const Key('guest-header')), findsOneWidget);
  });
}
