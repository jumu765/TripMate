import 'package:material_ui/material_ui.dart';

import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_riverpod/misc.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:tripmate/app/app.dart';
import 'package:tripmate/app/router.dart';
import 'package:tripmate/app/routes.dart';
import 'package:tripmate/core/logic/split_calculator.dart';
import 'package:tripmate/core/services/preferences.dart';
import 'package:tripmate/data/models/settlement.dart';
import 'package:tripmate/data/models/trip_member.dart';
import 'package:tripmate/data/repositories/repositories.dart';
import 'package:tripmate/features/auth/auth_controller.dart';
import 'package:tripmate/features/auth/sign_in_screen.dart';
import 'package:tripmate/features/auth/verify_email_screen.dart';
import 'package:tripmate/features/home/home_screen.dart';

import 'fake_code_auth.dart';

/// Interaction tests for the main screens, in demo (mock) mode.
///
/// Each test opens a screen on a phone-sized view, drives it like a user
/// (typing, tapping, submitting) and checks the visible result and the data
/// that was saved.
class Harness {
  Harness(this.tester, this.container);
  final WidgetTester tester;
  final ProviderContainer container;

  T read<T>(ProviderListenable<T> p) => container.read(p);

  Future<void> go(String path) async {
    container.read(routerProvider).go(path);
    await settle();
  }

  /// Opens [path] on top of the current screen, as a tap in the app does.
  Future<void> push(String path) async {
    unawaited(container.read(routerProvider).push(path));
    await settle();
  }

  /// Pumps long enough for mock latency, snackbars and route transitions.
  Future<void> settle([int ms = 2500]) async {
    for (var i = 0; i < ms ~/ 100; i++) {
      await tester.pump(const Duration(milliseconds: 100));
    }
  }

  Finder field(String label) =>
      find.ancestor(of: find.text(label), matching: find.byType(TextField));

  /// Scrolls the screen's main list until [f] is built and on screen.
  /// Forms are lazy lists, so widgets far down do not exist until scrolled.
  Future<void> reveal(Finder f) async {
    if (f.evaluate().isEmpty) {
      // The page's own list: vertical, and not the inner scroller of a
      // multi-line text field.
      final lists = find.byElementPredicate(
        (e) =>
            e.widget is Scrollable &&
            axisDirectionToAxis((e.widget as Scrollable).axisDirection) ==
                Axis.vertical &&
            e.findAncestorWidgetOfExactType<EditableText>() == null,
      );
      // Look further down first, then back up.
      for (var n = 0; n < 40 && f.evaluate().isEmpty; n++) {
        await tester.drag(lists.last, const Offset(0, -250));
        await tester.pump();
      }
      for (var n = 0; n < 80 && f.evaluate().isEmpty; n++) {
        await tester.drag(lists.last, const Offset(0, 250));
        await tester.pump();
      }
    }
    await tester.ensureVisible(f.first);
    await tester.pump();
  }

  Future<void> type(String label, String text) async {
    final f = field(label);
    await reveal(f);
    await tester.enterText(f.first, text);
    await tester.pump();
  }

  Future<void> tap(Finder f) async {
    await reveal(f);
    await tester.tap(f.first, warnIfMissed: false);
    await tester.pump();
  }

  Future<void> tapText(String text) => tap(find.text(text));

  /// Expects [text] somewhere on the screen, scrolling to find it.
  Future<void> expectShown(String text) async {
    final f = find.text(text);
    if (f.evaluate().isEmpty) {
      try {
        await reveal(f);
      } on StateError {
        // Not found anywhere: fall through to the failing expectation.
      }
    }
    expect(f, findsWidgets, reason: text);
  }
}

Future<Harness> start(
  WidgetTester tester, {
  bool signedIn = true,
  bool dark = false,
  Size size = const Size(1080, 2340),
  double ratio = 2.75,
  List<Override> overrides = const [],
}) async {
  tester.view.physicalSize = size;
  tester.view.devicePixelRatio = ratio;
  addTearDown(tester.view.reset);
  SharedPreferences.setMockInitialValues({
    PrefKeys.onboardingSeen: true,
    PrefKeys.rememberMe: signedIn,
    PrefKeys.themeMode: dark ? 'dark' : 'light',
  });
  final sp = await SharedPreferences.getInstance();
  final container = ProviderContainer(
    overrides: [sharedPreferencesProvider.overrideWithValue(sp), ...overrides],
  );
  addTearDown(container.dispose);
  await tester.pumpWidget(
    UncontrolledProviderScope(
      container: container,
      child: const TripMateApp(useGoogleFonts: false),
    ),
  );
  final h = Harness(tester, container);
  await h.settle(2600); // splash
  return h;
}

Future<void> finish(Harness h) async {
  final e = h.tester.takeException();
  expect(e, isNull, reason: e is FlutterError ? e.toStringDeep() : '$e');
  await h.tester.pumpWidget(const SizedBox());
  await h.settle(2000);
}

void main() {
  group('Login', () {
    testWidgets('empty form shows field errors', (tester) async {
      final h = await start(tester, signedIn: false);
      // Guests start on Home; open sign-in as the Log in button does.
      await h.go(AppRoutes.signIn);
      expect(find.byType(SignInScreen), findsOneWidget);
      await h.tapText('Sign in');
      await h.settle(300);
      expect(find.text('Email is required'), findsOneWidget);
      expect(find.text('Password is required'), findsOneWidget);
      await finish(h);
    });

    testWidgets('invalid email is rejected', (tester) async {
      final h = await start(tester, signedIn: false);
      // Guests start on Home; open sign-in as the Log in button does.
      await h.go(AppRoutes.signIn);
      await h.type('Email', 'not-an-email');
      await h.type('Password', 'TripMate2026');
      await h.tapText('Sign in');
      await h.settle(300);
      expect(find.text('Enter a valid email address'), findsOneWidget);
      expect(find.byType(SignInScreen), findsOneWidget);
      await finish(h);
    });

    testWidgets('a failed sign-in shows the error and stays', (tester) async {
      final h = await start(tester, signedIn: false);
      // Guests start on Home; open sign-in as the Log in button does.
      await h.go(AppRoutes.signIn);
      await h.type('Email', 'error@example.com');
      await h.type('Password', 'TripMate2026');
      await h.tapText('Sign in');
      await h.settle();
      expect(find.byType(SignInScreen), findsOneWidget);
      expect(find.byType(HomeScreen), findsNothing);
      await finish(h);
    });

    testWidgets('valid credentials open the home dashboard', (tester) async {
      final h = await start(tester, signedIn: false);
      // Guests start on Home; open sign-in as the Log in button does.
      await h.go(AppRoutes.signIn);
      await h.type('Email', 'ayaan@tripmate.dev');
      await h.type('Password', 'TripMate2026');
      await h.tapText('Sign in');
      await h.settle();
      expect(find.byType(HomeScreen), findsOneWidget);
      await finish(h);
    });
  });

  group('Registration', () {
    testWidgets('validates name, password match and terms', (tester) async {
      final h = await start(tester, signedIn: false);
      await h.go(AppRoutes.signUp);
      await h.type('Full name', 'A');
      await h.type('Email', 'new@tripmate.dev');
      await h.type('Password', 'TripMate2026');
      await h.type('Confirm password', 'TripMate2027');
      await h.tapText('Create account');
      await h.settle(300);
      expect(find.text('Name is too short'), findsOneWidget);
      expect(find.text('Passwords do not match'), findsOneWidget);
      expect(find.byType(VerifyEmailScreen), findsNothing);
      await finish(h);
    });

    testWidgets('a valid form goes to email verification', (tester) async {
      // With a server that emails codes (demo mode itself skips this step).
      final h = await start(
        tester,
        signedIn: false,
        overrides: [authProvider.overrideWith(FakeCodeAuth.new)],
      );
      await h.go(AppRoutes.signUp);
      await h.type('Full name', 'Nadia Rahman');
      await h.type('Email', 'nadia@tripmate.dev');
      await h.type('Password', 'TripMate2026');
      await h.type('Confirm password', 'TripMate2026');
      await h.tap(find.byType(Checkbox));
      await h.tapText('Create account');
      await h.settle();
      expect(find.byType(VerifyEmailScreen), findsOneWidget);
      await finish(h);
    });
  });

  group('Home dashboard', () {
    testWidgets('shows the user\'s trips and money summary', (tester) async {
      final h = await start(tester);
      expect(find.byType(HomeScreen), findsOneWidget);
      expect(find.textContaining("Cox's Bazar"), findsWidgets);
      // The money summary is further down, below Explore Bangladesh.
      await h.reveal(find.textContaining('৳'));
      expect(find.textContaining('৳'), findsWidgets);
      await finish(h);
    });

    testWidgets('fits a small phone and a large phone', (tester) async {
      for (final size in [const Size(720, 1280), const Size(1440, 3200)]) {
        final h = await start(tester, size: size, ratio: 2);
        expect(find.byType(HomeScreen), findsOneWidget);
        await finish(h);
      }
    });
  });

  group('Trip creation and editing', () {
    testWidgets('blocks an empty trip with clear errors', (tester) async {
      final h = await start(tester);
      final before = h.read(tripsProvider).length;
      await h.go(AppRoutes.createTrip);
      await h.tapText('Create trip');
      await h.settle(300);
      await h.expectShown('Choose the trip dates');
      await h.expectShown('Destination is required');
      await h.expectShown('Trip title is required');
      expect(h.read(tripsProvider).length, before);
      await finish(h);
    });

    testWidgets('rejects an invalid budget', (tester) async {
      final h = await start(tester);
      await h.go(AppRoutes.createTrip);
      await h.type('Estimated total budget (optional)', '12.345');
      await h.tapText('Create trip');
      await h.settle(300);
      expect(find.text('Use at most 2 decimal places'), findsOneWidget);
      await finish(h);
    });

    testWidgets('editing a trip saves the new title and budget', (
      tester,
    ) async {
      final h = await start(tester);
      await h.go(AppRoutes.trip('t1'));
      await h.go(AppRoutes.editTrip('t1'));
      await h.type('Trip title', 'Beach Week');
      await h.type('Estimated total budget (optional)', '50000');
      await h.tapText('Save changes');
      await h.settle();
      final t = h.read(tripsProvider).firstWhere((t) => t.id == 't1');
      expect(t.title, 'Beach Week');
      expect(t.budgetCents, 5000000);
      await finish(h);
    });
  });

  group('Trip details', () {
    testWidgets('overview shows title and budget progress', (tester) async {
      final h = await start(tester);
      await h.go(AppRoutes.trip('t1'));
      expect(find.text("Cox's Bazar Beach Escape"), findsWidgets);
      expect(find.text('Budget'), findsWidgets);
      expect(find.textContaining('% used'), findsOneWidget);
      await finish(h);
    });

    testWidgets('every tab opens', (tester) async {
      final h = await start(tester);
      for (final tab in [
        'overview',
        'itinerary',
        'members',
        'expenses',
        'settlements',
        'settings',
      ]) {
        await h.go(AppRoutes.trip('t1', tab: tab));
        expect(tester.takeException(), isNull, reason: tab);
      }
      await finish(h);
    });
  });

  group('Member management', () {
    testWidgets('inviting by email creates a pending invitation', (
      tester,
    ) async {
      final h = await start(tester);
      final before = h.read(membersProvider).length;
      await h.go(AppRoutes.trip('t1', tab: 'members'));
      await h.push(AppRoutes.inviteMember('t1'));
      await tester.enterText(find.byType(TextField).first, 'imran');
      await h.settle(500);
      await h.tapText('Imran Hossain');
      await h.tapText('Send 1 invitation');
      await h.settle();
      final members = h.read(membersProvider);
      expect(members.length, before + 1);
      final invite = members.firstWhere(
        (m) => m.tripId == 't1' && m.userId == 'u8',
        orElse: () => members.last,
      );
      expect(invite.status, MembershipStatus.invited);
      await finish(h);
    });

    testWidgets('demo mode refuses unknown emails with a clear message', (
      tester,
    ) async {
      final h = await start(tester);
      final before = h.read(membersProvider).length;
      await h.go(AppRoutes.trip('t1', tab: 'members'));
      await h.push(AppRoutes.inviteMember('t1'));
      await tester.enterText(
        find.byType(TextField).first,
        'stranger@tripmate.dev',
      );
      await h.settle(500);
      await h.tapText('Invite by email');
      await h.settle();
      expect(h.read(membersProvider).length, before);
      expect(find.textContaining('Demo mode can only invite'), findsOneWidget);
      await finish(h);
    });
  });

  group('Itinerary', () {
    testWidgets('activity form validates and saves', (tester) async {
      final h = await start(tester);
      final before = h.read(itineraryProvider).length;
      await h.go(AppRoutes.trip('t1', tab: 'itinerary'));
      await h.go(AppRoutes.addActivity('t1'));
      await h.tapText('Add to itinerary');
      await h.settle(300);
      await h.expectShown('Location is required');
      await h.expectShown('Activity title is required');

      await h.type('Activity title', 'Sunset walk');
      await h.type('Location', 'Laboni Point');
      await h.type('Estimated cost (optional)', '300');
      await h.tapText('Add to itinerary');
      await h.settle();
      final items = h.read(itineraryProvider);
      expect(items.length, before + 1);
      expect(items.any((i) => i.title == 'Sunset walk'), isTrue);
      await finish(h);
    });
  });

  group('Expenses and splitting', () {
    testWidgets('requires amount and description', (tester) async {
      final h = await start(tester);
      final before = h.read(expensesProvider).length;
      await h.go(AppRoutes.addExpenseFor('t1'));
      await h.tapText('Save expense');
      await h.settle(300);
      await h.expectShown('Description is required');
      await h.expectShown('Amount is required');
      expect(h.read(expensesProvider).length, before);
      await finish(h);
    });

    testWidgets('an equal split saves shares that add up', (tester) async {
      final h = await start(tester);
      final before = h.read(expensesProvider).length;
      await h.go(AppRoutes.addExpenseFor('t1'));
      await tester.enterText(find.byType(TextField).first, '1000');
      await tester.pump();
      await h.type('What was it for?', 'Boat ride');
      await h.tapText('Save expense');
      await h.settle();
      final list = h.read(expensesProvider);
      expect(list.length, before + 1);
      final e = list.firstWhere((e) => e.title == 'Boat ride');
      expect(e.amountCents, 100000);
      expect(SplitCalculator.sum(e.shares), 100000);
      final v = e.shares.values;
      expect(
        v.reduce((a, b) => a > b ? a : b) - v.reduce((a, b) => a < b ? a : b),
        lessThanOrEqualTo(1),
      );
      await finish(h);
    });

    testWidgets('custom amounts that do not add up block saving', (
      tester,
    ) async {
      final h = await start(tester);
      final before = h.read(expensesProvider).length;
      await h.go(AppRoutes.addExpenseFor('t1'));
      await tester.enterText(find.byType(TextField).first, '1000');
      await tester.pump();
      await h.type('What was it for?', 'Hotel');
      await h.tapText('Amounts');
      await h.settle(300);
      // Switching pre-fills an even split of ৳1000. Raising the total
      // afterwards leaves the shares ৳200 short.
      await tester.enterText(find.byType(TextField).first, '1200');
      await tester.pump();
      await h.tapText('Save expense');
      await h.settle();
      expect(h.read(expensesProvider).length, before);
      expect(find.textContaining('less than the total'), findsWidgets);
      await finish(h);
    });
  });

  group('Settlements', () {
    testWidgets('recording a payment creates a settlement', (tester) async {
      final h = await start(tester);
      final before = h.read(settlementsProvider).length;
      final oldIds = {for (final s in h.read(settlementsProvider)) s.id};
      await h.go(AppRoutes.trip('t1', tab: 'settlements'));
      await h.push(AppRoutes.recordSettlement('t1'));
      await h.type('Amount', '500');
      await h.tapText('Record payment');
      await h.settle();
      final list = h.read(settlementsProvider);
      if (list.length == before) {
        // The form needs a payee first: pick the first option.
        await h.tap(find.text('Who received'));
        await h.settle(500);
        await tester.tap(find.byType(DropdownMenuItem<String>).last);
        await h.settle(500);
        await h.tapText('Record payment');
        await h.settle();
      }
      final after = h.read(settlementsProvider);
      expect(after.length, before + 1);
      final added = after.firstWhere((s) => !oldIds.contains(s.id));
      expect(added.amountCents, 50000);
      // The receiver recording a payment confirms it at once; otherwise it
      // waits for the receiver.
      expect(
        added.status,
        added.toUserId == 'u1'
            ? SettlementStatus.confirmed
            : SettlementStatus.pending,
      );
      expect(added.fromUserId, isNot(added.toUserId));
      await finish(h);
    });

    testWidgets('rejects a zero amount', (tester) async {
      final h = await start(tester);
      await h.go(AppRoutes.recordSettlement('t1'));
      await h.type('Amount', '0');
      await h.tapText('Record payment');
      await h.settle(300);
      expect(find.text('Amount must be greater than zero'), findsOneWidget);
      await finish(h);
    });
  });

  group('Profile and settings', () {
    testWidgets('editing the profile saves the new name', (tester) async {
      final h = await start(tester);
      await h.go(AppRoutes.profile);
      await h.push(AppRoutes.editProfile);
      await h.type('Full name', 'Ayaan R.');
      await h.tapText('Save changes');
      await h.settle();
      final me = h.read(usersProvider).firstWhere((u) => u.id == 'u1');
      expect(me.name, 'Ayaan R.');
      await finish(h);
    });

    testWidgets('profile rejects an invalid phone number', (tester) async {
      final h = await start(tester);
      await h.go(AppRoutes.editProfile);
      await h.type('Phone number (optional)', '123');
      await h.tapText('Save changes');
      await h.settle(300);
      expect(find.text('Enter a valid phone number'), findsOneWidget);
      await finish(h);
    });

    testWidgets('settings opens in light and dark mode', (tester) async {
      for (final dark in [false, true]) {
        final h = await start(tester, dark: dark);
        await h.go(AppRoutes.settings);
        expect(
          Theme.of(tester.element(find.byType(Scaffold).last)).brightness,
          dark ? Brightness.dark : Brightness.light,
        );
        await finish(h);
      }
    });

    testWidgets('signing out returns to sign in', (tester) async {
      final h = await start(tester);
      await h.go(AppRoutes.settings);
      final out = find.text('Sign out');
      await h.tap(out);
      await h.settle(500);
      // Confirm dialog, when shown.
      final confirm = find.descendant(
        of: find.byType(Dialog),
        matching: find.text('Sign out'),
      );
      if (confirm.evaluate().isNotEmpty) await h.tap(confirm);
      await h.settle();
      expect(find.byType(SignInScreen), findsOneWidget);
      await finish(h);
    });
  });

  testWidgets('keyboard open does not overflow forms', (tester) async {
    final h = await start(tester, size: const Size(720, 1280), ratio: 2);
    for (final path in [
      AppRoutes.signIn,
      AppRoutes.createTrip,
      AppRoutes.addExpenseFor('t1'),
      AppRoutes.addActivity('t1'),
      AppRoutes.recordSettlement('t1'),
      AppRoutes.editProfile,
    ]) {
      // Simulate an on-screen keyboard taking ~40% of the screen.
      tester.view.viewInsets = const FakeViewPadding(bottom: 520);
      await h.go(path);
      expect(tester.takeException(), isNull, reason: path);
    }
    tester.view.resetViewInsets();
    await finish(h);
  });

  testWidgets('router keeps signed-in users off the sign-in screen', (
    tester,
  ) async {
    final h = await start(tester);
    final GoRouter router = h.read(routerProvider);
    router.go(AppRoutes.signIn);
    await h.settle();
    expect(find.byType(SignInScreen), findsNothing);
    await finish(h);
  });
}
