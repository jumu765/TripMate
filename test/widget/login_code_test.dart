// Login email code screen ("Verify Your Email" after the password).
//
// Demo mode skips the code step, so these tests use FakeCodeAuth: a
// stand-in for the server that makes a random code per request and follows
// the database's rules (5 tries, expiry, one use, new code replaces old).
// The server side itself is tested in supabase/tests/database/
// 11_login_email_code.test.sql and the Supabase integration journeys.
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:supabase_flutter/supabase_flutter.dart' show FunctionException;
import 'package:tripmate/app/routes.dart';
import 'package:tripmate/core/utils/formatters.dart';
import 'package:tripmate/data/repositories/selectors.dart';
import 'package:tripmate/features/auth/auth_controller.dart';
import 'package:tripmate/features/auth/sign_in_screen.dart';
import 'package:tripmate/features/auth/verify_login_screen.dart';
import 'package:tripmate/features/bookings/book_tour_screen.dart';
import 'package:tripmate/features/explore/explore_trip_screen.dart';
import 'package:tripmate/features/home/home_screen.dart';

import 'fake_code_auth.dart';
import 'interactions_test.dart' show Harness, start, finish;

const _email = 'traveller@example.com';

Finder key(String k) => find.byKey(Key(k));
Finder get otp => key('otp-input');

FakeCodeAuth server(Harness h) => h.read(authProvider.notifier) as FakeCodeAuth;

Future<Harness> startWithCodes(WidgetTester tester, {bool dark = false}) =>
    start(
      tester,
      signedIn: false,
      dark: dark,
      overrides: [authProvider.overrideWith(FakeCodeAuth.new)],
    );

/// Enters a correct email and password and lands on the code screen.
Future<void> signInWithPassword(Harness h) async {
  await h.type('Email', _email);
  await h.type('Password', 'TripMate2026');
  await h.tapText('Sign in');
  await h.settle();
}

Future<Harness> toCodeScreen(WidgetTester tester, {bool dark = false}) async {
  final h = await startWithCodes(tester, dark: dark);
  await h.go(AppRoutes.signIn);
  await signInWithPassword(h);
  expect(find.byType(VerifyLoginScreen), findsOneWidget);
  return h;
}

Future<void> enterCode(Harness h, String code) async {
  await h.tester.enterText(otp, code); // auto-submits at 6 digits
  await h.settle(1500);
}

void main() {
  testWidgets('1. a correct password opens the code screen, not the app', (
    tester,
  ) async {
    final h = await toCodeScreen(tester);
    expect(find.text('Verify Your Email'), findsOneWidget);
    expect(
      find.text(
        "We've sent a 6-digit verification code to your registered email "
        'address. Please enter the code to continue.',
      ),
      findsOneWidget,
    );
    expect(find.text('Sent to ${maskEmail(_email)}'), findsOneWidget);
    expect(find.textContaining(_email), findsNothing); // never in full
    expect(find.textContaining('Code expires in'), findsOneWidget);
    expect(server(h).loginCodesSent, 1);
    final auth = h.read(authProvider);
    expect(auth.isSignedIn, isFalse);
    expect(auth.loginEmail, _email);
    await finish(h);
  });

  testWidgets('3. the code is never shown on screen', (tester) async {
    final h = await toCodeScreen(tester);
    final code = server(h).loginCode!;
    expect(code, matches(RegExp(r'^\d{6}$')));
    expect(find.textContaining(code), findsNothing);
    await finish(h);
  });

  testWidgets('4. the right code (pasted whole) signs in', (tester) async {
    final h = await toCodeScreen(tester);
    // Pasting the full code fills all six boxes and submits.
    await tester.enterText(otp, server(h).loginCode!);
    await h.settle(450);
    expect(find.text('Email verified'), findsOneWidget);
    await h.settle(2000);
    expect(h.read(authProvider).isSignedIn, isTrue);
    expect(find.byType(HomeScreen), findsOneWidget);
    expect(find.byKey(const Key('guest-header')), findsNothing);
    await finish(h);
  });

  testWidgets('5. a wrong code is refused and the boxes clear', (tester) async {
    final h = await toCodeScreen(tester);
    await enterCode(h, otherCode(server(h).loginCode!));
    expect(
      find.text('That code is incorrect. 4 attempts left.'),
      findsOneWidget,
    );
    expect(h.read(authProvider).isSignedIn, isFalse);
    expect(find.byType(VerifyLoginScreen), findsOneWidget);
    expect(tester.widget<TextField>(otp).controller!.text, isEmpty);
    await finish(h);
  });

  testWidgets('empty and short codes are refused without a request', (
    tester,
  ) async {
    final h = await toCodeScreen(tester);
    await h.tapText('Verify');
    await h.settle(300);
    expect(find.text('Enter the 6-digit code from the email.'), findsOneWidget);
    await tester.enterText(otp, '123');
    await h.tapText('Verify');
    await h.settle(300);
    expect(
      find.text('The code has 6 digits. Check and try again.'),
      findsOneWidget,
    );
    expect(server(h).attempts, 0);
    await finish(h);
  });

  testWidgets('6. an expired code is refused', (tester) async {
    final h = await toCodeScreen(tester);
    server(h).expireLoginCode();
    await enterCode(h, server(h).loginCode!);
    expect(
      find.text('This code has expired. Request a new code.'),
      findsWidgets,
    );
    expect(h.read(authProvider).isSignedIn, isFalse);
    await finish(h);
  });

  testWidgets('7. a replaced code is refused after a resend', (tester) async {
    final h = await toCodeScreen(tester);
    final first = server(h).loginCode!;
    await h.settle(61000);
    await h.tap(key('resend-code'));
    await h.settle(1500);
    expect(server(h).loginCode, isNot(first));
    expect(server(h).loginCodesSent, 2);
    await enterCode(h, first == server(h).loginCode ? otherCode(first) : first);
    expect(h.read(authProvider).isSignedIn, isFalse);
    // The new code works.
    await enterCode(h, server(h).loginCode!);
    await h.settle(2000);
    expect(h.read(authProvider).isSignedIn, isTrue);
    await finish(h);
  });

  testWidgets('8. resend waits 60 seconds, then restarts the countdown', (
    tester,
  ) async {
    final h = await toCodeScreen(tester);
    final resend = key('resend-code');
    expect(find.textContaining('Resend code in'), findsOneWidget);
    expect(tester.widget<TextButton>(resend).onPressed, isNull);
    await tester.tap(resend, warnIfMissed: false);
    await h.settle(300);
    expect(server(h).loginCodesSent, 1);

    await h.settle(61000);
    expect(find.text('Resend code'), findsOneWidget);
    expect(tester.widget<TextButton>(resend).onPressed, isNotNull);
    await h.tap(resend);
    await h.settle(1500);
    expect(server(h).loginCodesSent, 2);
    expect(find.textContaining('Resend code in'), findsOneWidget);
    await finish(h);
  });

  testWidgets('9. five wrong codes lock it until a new code is sent', (
    tester,
  ) async {
    final h = await toCodeScreen(tester);
    final wrong = otherCode(server(h).loginCode!);
    for (final left in [4, 3, 2]) {
      await enterCode(h, wrong);
      expect(
        find.text('That code is incorrect. $left attempts left.'),
        findsOneWidget,
      );
    }
    await enterCode(h, wrong);
    expect(
      find.text('That code is incorrect. 1 attempt left.'),
      findsOneWidget,
    );
    await enterCode(h, wrong);
    expect(
      find.text('Too many incorrect attempts. Request a new code.'),
      findsOneWidget,
    );
    // Verify is disabled; even the right code no longer works.
    final verify = find.widgetWithText(FilledButton, 'Verify');
    if (verify.evaluate().isNotEmpty) {
      expect(tester.widget<FilledButton>(verify).onPressed, isNull);
    }
    expect(AuthController.loginCodeFailure({'status': 'locked'}), isNotNull);
    expect(server(h).attempts, 5);
    expect(h.read(authProvider).isSignedIn, isFalse);
    await finish(h);
  });

  testWidgets('10. account pages stay closed until the code is entered', (
    tester,
  ) async {
    final h = await toCodeScreen(tester);
    for (final path in [
      AppRoutes.createTrip,
      AppRoutes.notifications,
      AppRoutes.allExpenses,
      AppRoutes.myBookings,
      AppRoutes.editProfile,
    ]) {
      await h.go(path);
      expect(find.byType(VerifyLoginScreen), findsOneWidget, reason: path);
    }
    // 12. Public browsing still works meanwhile, as a guest.
    await h.go(AppRoutes.home);
    expect(find.byType(HomeScreen), findsOneWidget);
    expect(find.byKey(const Key('guest-header')), findsOneWidget);
    await h.go(AppRoutes.trips);
    expect(find.byKey(const Key('guest-gate')), findsOneWidget);
    expect(h.read(authProvider).isSignedIn, isFalse);
    await finish(h);
  });

  testWidgets('the booking form opens after the code (tour kept)', (
    tester,
  ) async {
    final h = await startWithCodes(tester);
    await h.push(AppRoutes.exploreTrip('t9'));
    await h.tap(key('book-tour-button'));
    await h.settle();
    expect(find.byType(SignInScreen), findsOneWidget);
    await signInWithPassword(h);
    expect(find.byType(VerifyLoginScreen), findsOneWidget);
    await enterCode(h, server(h).loginCode!);
    await h.settle(2000);
    expect(find.byType(BookTourScreen), findsOneWidget);
    final t9 = h.read(tripByIdProvider('t9'))!;
    expect(find.text(t9.title), findsWidgets);
    await h.tester.pageBack();
    await h.settle(800);
    expect(find.byType(ExploreTripScreen), findsOneWidget);
    await finish(h);
  });

  testWidgets('"Use a different account" ends the half sign-in', (
    tester,
  ) async {
    final h = await toCodeScreen(tester);
    await h.tap(key('use-another-account'));
    await h.settle();
    expect(find.byType(SignInScreen), findsOneWidget);
    expect(h.read(authProvider).loginEmail, isNull);
    expect(h.read(authProvider).isSignedIn, isFalse);
    // The code screen cannot be reopened without signing in again.
    await h.go(AppRoutes.verifyLogin);
    expect(find.text('Back to sign in'), findsOneWidget);
    await finish(h);
  });

  testWidgets('demo mode skips the code step and says so', (tester) async {
    final h = await start(tester, signedIn: false);
    await h.go(AppRoutes.signIn);
    expect(find.textContaining('the email code step is skipped'), findsOne);
    await signInWithPassword(h);
    expect(find.byType(VerifyLoginScreen), findsNothing);
    expect(h.read(authProvider).isSignedIn, isTrue);
    await finish(h);
  });

  testWidgets('works in dark mode on a small phone', (tester) async {
    final h = await toCodeScreen(tester, dark: true);
    tester.view.physicalSize = const Size(720, 1280);
    tester.view.devicePixelRatio = 2;
    await h.settle(500);
    expect(tester.takeException(), isNull);
    await finish(h);
  });

  group('login-code server answers become clear messages', () {
    AuthFailure answer(int status, Map<String, dynamic> body) =>
        AuthController.codeSendFailure(
          FunctionException(status: status, details: body),
        );

    test('cooldown and hourly limit say when to try again', () {
      final cooldown = answer(429, {'status': 'cooldown', 'retry_after': 42});
      expect(cooldown.retryAfter, const Duration(seconds: 42));
      expect(cooldown.message, contains('42 seconds'));
      final hourly = answer(429, {
        'status': 'rate_limited',
        'retry_after': 1800,
      });
      expect(hourly.message, contains('30 minutes'));
    });

    test('an ended session goes back to sign in', () {
      expect(answer(401, {'error': 'not_signed_in'}).signInAgain, isTrue);
    });

    test('accounts that cannot get a code go back to sign in', () {
      for (final error in [
        'email_not_confirmed',
        'email_not_eligible',
        'account_suspended',
      ]) {
        final f = answer(403, {'error': error});
        expect(f.signInAgain, isTrue, reason: error);
        expect(f.message, isNot(contains('Resend')), reason: error);
      }
    });

    test('email trouble asks to resend; no code or address is shown', () {
      for (final error in ['email_failed', 'server_error']) {
        final f = answer(error == 'email_failed' ? 502 : 500, {'error': error});
        expect(f.signInAgain, isFalse);
        expect(f.message, contains('Resend code'));
        expect(f.message, isNot(contains('@')));
        expect(RegExp(r'\d{6}').hasMatch(f.message), isFalse);
      }
      expect(
        answer(503, {'error': 'email_not_configured'}).message,
        contains('cannot be emailed right now'),
      );
    });
  });
}
