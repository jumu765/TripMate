import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:tripmate/app/routes.dart';
import 'package:tripmate/core/services/preferences.dart';
import 'package:tripmate/core/utils/formatters.dart';
import 'package:tripmate/features/auth/auth_controller.dart';
import 'package:tripmate/features/auth/profile_setup_screen.dart';
import 'package:tripmate/features/auth/sign_up_screen.dart';
import 'package:tripmate/features/auth/verify_email_screen.dart';
import 'package:tripmate/features/home/home_screen.dart';

import 'fake_code_auth.dart';
import 'interactions_test.dart' show Harness, start, finish;

const _email = 'nadia@tripmate.dev';

/// Signs up with a stand-in for the server's email codes (demo mode itself
/// skips this step) and lands on the verify screen.
Future<Harness> signUpToVerify(WidgetTester tester, {bool dark = false}) async {
  final h = await start(
    tester,
    signedIn: false,
    dark: dark,
    overrides: [authProvider.overrideWith(FakeCodeAuth.new)],
  );
  await h.go(AppRoutes.signUp);
  await h.type('Full name', 'Nadia Rahman');
  await h.type('Email', _email);
  await h.type('Password', 'TripMate2026');
  await h.type('Confirm password', 'TripMate2026');
  await h.tap(find.byType(Checkbox));
  await h.tapText('Create account');
  await h.settle();
  expect(find.byType(VerifyEmailScreen), findsOneWidget);
  return h;
}

Finder get otp => find.byKey(const Key('otp-input'));

FakeCodeAuth server(Harness h) => h.read(authProvider.notifier) as FakeCodeAuth;

void main() {
  testWidgets('shows the title, message and masked email', (tester) async {
    final h = await signUpToVerify(tester);
    expect(find.text('Verify Your Email'), findsOneWidget);
    expect(
      find.text("We've sent a 6-digit verification code to your email."),
      findsOneWidget,
    );
    expect(find.text('Sent to ${maskEmail(_email)}'), findsOneWidget);
    expect(find.textContaining(_email), findsNothing); // never in full
    expect(h.read(authProvider).pendingEmail, _email);
    expect(h.read(authProvider).isSignedIn, isFalse);
    await finish(h);
  });

  testWidgets('accepts only digits, at most six', (tester) async {
    final h = await signUpToVerify(tester);
    await tester.enterText(otp, '12ab3');
    await tester.pump();
    expect(tester.widget<TextField>(otp).controller!.text, '123');
    await tester.enterText(otp, '12345678');
    await tester.pump();
    expect(tester.widget<TextField>(otp).controller!.text.length, 6);
    await finish(h);
  });

  testWidgets('empty and short codes are refused without a request', (
    tester,
  ) async {
    final h = await signUpToVerify(tester);
    await h.tapText('Verify Email');
    await h.settle(300);
    expect(find.text('Enter the 6-digit code from the email.'), findsOneWidget);
    await tester.enterText(otp, '123');
    await h.tapText('Verify Email');
    await h.settle(300);
    expect(
      find.text('The code has 6 digits. Check and try again.'),
      findsOneWidget,
    );
    expect(h.read(authProvider).isSignedIn, isFalse);
    await finish(h);
  });

  testWidgets('a wrong code shows an error and stays unverified', (
    tester,
  ) async {
    final h = await signUpToVerify(tester);
    // Auto-submits at 6 digits.
    await tester.enterText(otp, otherCode(server(h).signUpCode!));
    await h.settle();
    expect(find.textContaining('not valid'), findsOneWidget);
    expect(find.byType(VerifyEmailScreen), findsOneWidget);
    expect(h.read(authProvider).isSignedIn, isFalse);
    // The field is cleared for another try.
    expect(tester.widget<TextField>(otp).controller!.text, isEmpty);
    await finish(h);
  });

  testWidgets('the right code signs in and continues to profile setup', (
    tester,
  ) async {
    final h = await signUpToVerify(tester);
    final code = server(h).signUpCode!;
    expect(find.textContaining(code), findsNothing); // never shown
    await tester.enterText(otp, code);
    await h.settle(3000);
    expect(h.read(authProvider).isSignedIn, isTrue);
    expect(find.byType(ProfileSetupScreen), findsOneWidget);
    expect(
      h.read(sharedPreferencesProvider).getString(PrefKeys.pendingEmail),
      isNull,
    );
    await finish(h);
  });

  testWidgets('resend waits for the countdown, then restarts it', (
    tester,
  ) async {
    final h = await signUpToVerify(tester);
    final resend = find.byKey(const Key('resend-code'));
    expect(find.textContaining('Resend code in'), findsOneWidget);
    expect(tester.widget<TextButton>(resend).onPressed, isNull);

    await h.settle(61000);
    expect(find.text('Resend code'), findsOneWidget);
    expect(tester.widget<TextButton>(resend).onPressed, isNotNull);

    await h.tap(resend);
    await h.settle(1500);
    expect(find.textContaining('Demo mode: no email'), findsWidgets);
    expect(find.textContaining('Resend code in'), findsOneWidget);
    await finish(h);
  });

  testWidgets('change email returns to a refilled sign-up form', (
    tester,
  ) async {
    final h = await signUpToVerify(tester);
    await h.tapText('Change email');
    await h.settle(500);
    await h.tap(
      find.descendant(
        of: find.byType(Dialog),
        matching: find.text('Change email'),
      ),
    );
    await h.settle();
    expect(find.byType(SignUpScreen), findsOneWidget);
    expect(find.text(_email), findsOneWidget);
    expect(find.text('Nadia Rahman'), findsOneWidget);
    expect(h.read(authProvider).pendingEmail, isNull);
    await finish(h);
  });

  testWidgets('an unverified sign-up cannot open account pages', (
    tester,
  ) async {
    final h = await signUpToVerify(tester);
    // Until the code is entered the person is a guest: account pages send
    // them back to the code screen ...
    for (final path in [
      AppRoutes.createTrip,
      AppRoutes.notifications,
      AppRoutes.allExpenses,
      AppRoutes.myBookings,
    ]) {
      await h.go(path);
      expect(find.byType(VerifyEmailScreen), findsOneWidget, reason: path);
    }
    // ... and Home is the guest view, never the signed-in dashboard.
    await h.go(AppRoutes.home);
    expect(find.byType(HomeScreen), findsOneWidget);
    expect(find.byKey(const Key('guest-header')), findsOneWidget);
    expect(find.byTooltip('Notifications'), findsNothing);
    await h.go(AppRoutes.trips);
    expect(find.byKey(const Key('guest-gate')), findsOneWidget);
    expect(h.read(authProvider).isSignedIn, isFalse);
    await finish(h);
  });

  testWidgets('demo mode skips the code step and says so', (tester) async {
    final h = await start(tester, signedIn: false);
    await h.go(AppRoutes.signUp);
    await h.type('Full name', 'Nadia Rahman');
    await h.type('Email', _email);
    await h.type('Password', 'TripMate2026');
    await h.type('Confirm password', 'TripMate2026');
    await h.tap(find.byType(Checkbox));
    await h.tapText('Create account');
    await h.settle(3000);
    expect(find.byType(VerifyEmailScreen), findsNothing);
    expect(find.byType(ProfileSetupScreen), findsOneWidget);
    expect(h.read(authProvider).isSignedIn, isTrue);
    await finish(h);
  });

  testWidgets('works in dark mode on a small phone', (tester) async {
    final h = await signUpToVerify(tester, dark: true);
    tester.view.physicalSize = const Size(720, 1280);
    tester.view.devicePixelRatio = 2;
    await h.settle(500);
    expect(tester.takeException(), isNull);
    await finish(h);
  });
}
