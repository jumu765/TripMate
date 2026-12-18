// End-to-end user journeys against a running LOCAL Supabase stack.
//
// These tests drive the app's real AuthController and SupabaseBackend (the
// same code the screens call) with three fresh test accounts, and check the
// results both in the app's cache and directly in the database through the
// public API. Email codes are read from the local Mailpit inbox.
//
// They are skipped unless SUPABASE_URL is defined. Run them with:
//
//   npx supabase start
//   flutter test test/integration --dart-define-from-file=<file>
//
// where <file> holds SUPABASE_URL, SUPABASE_PUBLISHABLE_KEY and optionally
// MAILPIT_URL. Only the public publishable key is used. The tests refuse to
// run against anything but 127.0.0.1 / localhost.

@Tags(['integration'])
@Timeout(Duration(minutes: 3))
library;

import 'dart:convert';
import 'dart:io';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_riverpod/misc.dart' show ProviderListenable;
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:supabase_flutter/supabase_flutter.dart' hide AuthState;
import 'package:tripmate/core/config/app_config.dart';
import 'package:tripmate/core/logic/balance_calculator.dart';
import 'package:tripmate/core/logic/booking_rules.dart';
import 'package:tripmate/core/logic/split_calculator.dart';
import 'package:tripmate/core/services/preferences.dart';
import 'package:tripmate/data/backend/backend.dart';
import 'package:tripmate/data/backend/mappers.dart';
import 'package:tripmate/data/models/app_notification.dart';
import 'package:tripmate/data/models/booking.dart';
import 'package:tripmate/data/models/expense.dart';
import 'package:tripmate/data/models/itinerary_item.dart';
import 'package:tripmate/data/models/settlement.dart';
import 'package:tripmate/data/models/trip.dart';
import 'package:tripmate/data/models/trip_member.dart';
import 'package:tripmate/data/repositories/repositories.dart';
import 'package:tripmate/data/repositories/selectors.dart';
import 'package:tripmate/features/auth/auth_controller.dart';
import 'package:tripmate/features/explore_bd/data/explore_providers.dart';
import 'package:tripmate/features/explore_bd/data/explore_repository.dart';

const _url = String.fromEnvironment('SUPABASE_URL');
const _key = String.fromEnvironment('SUPABASE_PUBLISHABLE_KEY');
const _mailpit = String.fromEnvironment(
  'MAILPIT_URL',
  defaultValue: 'http://127.0.0.1:54324',
);

const _password = 'Journey2026pass';
const _newPassword = 'Changed2026pass';

/// One signed-in app instance: its own Supabase client and provider
/// container, like one phone.
class _App {
  _App(this.email, this.name);

  final String email;
  final String name;
  late final SupabaseClient db;
  late final ProviderContainer c;

  Future<void> start(SharedPreferences prefs) async {
    db = SupabaseClient(
      _url,
      _key,
      authOptions: const AuthClientOptions(authFlowType: AuthFlowType.implicit),
    );
    c = ProviderContainer(
      overrides: [
        sharedPreferencesProvider.overrideWithValue(prefs),
        dataModeProvider.overrideWithValue(DataMode.supabase),
        supabaseClientProvider.overrideWithValue(db),
      ],
    );
    c.listen(authProvider, (_, _) {});
  }

  AuthController get auth => c.read(authProvider.notifier);
  TripMateBackend get backend => c.read(backendProvider);
  String get id => c.read(authProvider).userId!;
  T read<T>(ProviderListenable<T> p) => c.read(p);
  Future<void> refresh() => backend.refresh();

  Future<void> dispose() async {
    c.dispose();
    await db.dispose();
  }
}

/// Plain text and HTML of a Mailpit message.
Future<String> _messageText(String id) async {
  final client = HttpClient();
  try {
    final full = await (await client.getUrl(
      Uri.parse('$_mailpit/api/v1/message/$id'),
    )).close();
    final msg = jsonDecode(
      await full.transform(utf8.decoder).join(),
    ) as Map<String, dynamic>;
    return '${msg['Text'] ?? ''} ${msg['HTML'] ?? ''}';
  } finally {
    client.close();
  }
}

/// Signs in like a person on the phone: email and password first, then the
/// login code emailed to the registered address (read from Mailpit). Checks
/// that the password alone does not sign in and that the code went only to
/// that address. Waits out the 60-second cooldown if the same account asked
/// for a code a moment ago.
Future<void> _signInWithCode(
  _App app,
  String email,
  String password, {
  bool rememberMe = true,
}) async {
  const subject = 'Your TripMate sign-in code';
  final before = {for (final m in await _mails(email, subject)) m.id};
  await app.auth.signIn(
    email: email,
    password: password,
    rememberMe: rememberMe,
  );
  expect(app.read(authProvider).isSignedIn, isFalse, reason: 'password only');
  expect(app.read(authProvider).loginEmail, email);
  final issue = app.auth.loginCodeIssue;
  if (issue != null) {
    expect(issue.retryAfter, isNotNull, reason: issue.message);
    await Future<void>.delayed(issue.retryAfter! + const Duration(seconds: 1));
    await app.auth.resendLoginCode();
  }
  final code = await _codeFor(email, subject, skip: before);
  final sent = (await _mails(
    email,
    subject,
  )).firstWhere((m) => !before.contains(m.id));
  expect(sent.to, [email.toLowerCase()], reason: 'only the registered address');
  await app.auth.verifyLogin(code);
  expect(app.read(authProvider).isSignedIn, isTrue);
}

/// Newest 6-digit code sent to [email] whose subject contains [subject].
Future<String> _codeFor(
  String email,
  String subject, {
  Set<String> skip = const {},
}) async {
  final client = HttpClient();
  try {
    for (var attempt = 0; attempt < 40; attempt++) {
      final search = await client.getUrl(
        Uri.parse(
          '$_mailpit/api/v1/search?query=${Uri.encodeQueryComponent('to:"$email"')}',
        ),
      );
      final res = await search.close();
      final body = jsonDecode(
        await res.transform(utf8.decoder).join(),
      ) as Map<String, dynamic>;
      final messages = (body['messages'] as List? ?? const [])
          .cast<Map<String, dynamic>>();
      for (final m in messages) {
        if (!(m['Subject'] as String).contains(subject)) continue;
        if (skip.contains(m['ID'])) continue;
        final full = await (await client.getUrl(
          Uri.parse('$_mailpit/api/v1/message/${m['ID']}'),
        )).close();
        final msg = jsonDecode(
          await full.transform(utf8.decoder).join(),
        ) as Map<String, dynamic>;
        final text = '${msg['Text'] ?? ''} ${msg['HTML'] ?? ''}';
        final code = RegExp(r'\b(\d{6})\b').firstMatch(text)?.group(1);
        if (code != null) return code;
      }
      await Future<void>.delayed(const Duration(milliseconds: 250));
    }
  } finally {
    client.close();
  }
  throw StateError('No "$subject" email reached $email');
}

/// Every Mailpit message sent to [email] whose subject contains
/// [subject], newest first: (id, all recipients, 6-digit code).
Future<List<({String id, List<String> to, String code})>> _mails(
  String email,
  String subject,
) async {
  final client = HttpClient();
  try {
    final search = await client.getUrl(
      Uri.parse(
        '$_mailpit/api/v1/search?query=${Uri.encodeQueryComponent('to:"$email"')}',
      ),
    );
    final body = jsonDecode(
      await (await search.close()).transform(utf8.decoder).join(),
    ) as Map<String, dynamic>;
    final out = <({String id, List<String> to, String code})>[];
    for (final m
        in (body['messages'] as List? ?? const [])
            .cast<Map<String, dynamic>>()) {
      if (!(m['Subject'] as String).contains(subject)) continue;
      final full = await (await client.getUrl(
        Uri.parse('$_mailpit/api/v1/message/${m['ID']}'),
      )).close();
      final msg = jsonDecode(
        await full.transform(utf8.decoder).join(),
      ) as Map<String, dynamic>;
      final recipients = [
        for (final field in ['To', 'Cc', 'Bcc'])
          for (final r in (msg[field] as List? ?? const []))
            ((r as Map)['Address'] as String).toLowerCase(),
      ];
      final code = RegExp(r'\b(\d{6})\b')
          .firstMatch('${msg['Text'] ?? ''} ${msg['HTML'] ?? ''}')
          ?.group(1);
      if (code != null) {
        out.add((id: m['ID'] as String, to: recipients, code: code));
      }
    }
    return out;
  } finally {
    client.close();
  }
}

/// Waits until [email] has more than [already] messages matching [subject].
Future<List<({String id, List<String> to, String code})>> _waitForMail(
  String email,
  String subject,
  int already,
) async {
  for (var i = 0; i < 40; i++) {
    final list = await _mails(email, subject);
    if (list.length > already) return list;
    await Future<void>.delayed(const Duration(milliseconds: 250));
  }
  throw StateError('No new "$subject" email reached $email');
}

Future<int> _httpStatus(String url) async {
  final client = HttpClient();
  try {
    final res = await (await client.getUrl(Uri.parse(url))).close();
    await res.drain<void>();
    return res.statusCode;
  } finally {
    client.close();
  }
}

/// A valid 1×1 PNG, written to a temp file (stands in for a picked photo).
Future<String> _png(String name) async {
  const bytes =
      'iVBORw0KGgoAAAANSUhEUgAAAAEAAAABCAYAAAAfFcSJAAAADUlEQVR42mNkYPhfDwAChwGA60e6kgAAAABJRU5ErkJggg==';
  final dir = await Directory.systemTemp.createTemp('tripmate_it_');
  final file = File('${dir.path}${Platform.pathSeparator}$name.png');
  await file.writeAsBytes(base64Decode(bytes));
  return file.path;
}

Matcher _fails([Pattern? message]) => throwsA(
  isA<BackendFailure>().having(
    (e) => e.message,
    'message',
    message == null ? isNotEmpty : contains(message),
  ),
);

void main() {
  final configured = _url.isNotEmpty && _key.isNotEmpty;
  final local =
      _url.startsWith('http://127.0.0.1') ||
      _url.startsWith('http://localhost');

  group(
    'Supabase journeys',
    skip: !configured
        ? 'Set SUPABASE_URL and SUPABASE_PUBLISHABLE_KEY to run'
        : (!local ? 'Refusing to run against a non-local stack' : false),
    () {
      final run = DateTime.now().millisecondsSinceEpoch;
      final alice = _App('it-$run-alice@example.com', 'Alice Journey');
      final bob = _App('it-$run-bob@example.com', 'Bob Journey');
      final cara = _App('it-$run-cara@example.com', 'Cara Journey');
      late String tripId;
      late String publicTripId;
      final today = DateTime.now();
      final start = DateTime(today.year, today.month, today.day + 5);
      final end = DateTime(today.year, today.month, today.day + 8);

      setUpAll(() async {
        SharedPreferences.setMockInitialValues({});
        final prefs = await SharedPreferences.getInstance();
        for (final a in [alice, bob, cara]) {
          await a.start(prefs);
        }
      });

      tearDownAll(() async {
        for (final a in [alice, bob, cara]) {
          await a.dispose();
        }
      });

      Future<void> register(_App a) async {
        await a.auth.signUp(name: a.name, email: a.email, password: _password);
        expect(a.read(authProvider).pendingEmail, a.email);
        expect(a.read(authProvider).isSignedIn, isFalse);
        final code = await _codeFor(a.email, 'verification code');
        await a.auth.verifyEmail(code);
        expect(a.read(authProvider).isSignedIn, isTrue);
        await a.refresh();
      }

      test('1. register and set up the profile', () async {
        // A wrong code is refused with a readable message.
        await alice.auth.signUp(
          name: alice.name,
          email: alice.email,
          password: _password,
        );
        await expectLater(
          alice.auth.verifyEmail('000000'),
          throwsA(isA<AuthFailure>()),
        );
        final code = await _codeFor(alice.email, 'verification code');
        await alice.auth.verifyEmail(code);
        await alice.refresh();

        final me = alice.read(currentUserProvider);
        expect(me.name, alice.name);
        expect(me.email, alice.email);
        expect(alice.read(syncStatusProvider).loadedOnce, isTrue);

        final avatar = await _png('avatar');
        await alice.backend.updateProfile(
          me.copyWith(
            phone: '+880 1711 000000',
            country: 'Bangladesh',
            bio: 'Integration journey',
            avatarPath: avatar,
          ),
        );
        final row = await alice.db
            .from('profiles')
            .select()
            .eq('id', alice.id)
            .single();
        expect(row['phone'], '+880 1711 000000');
        expect(row['bio'], 'Integration journey');
        expect(row['avatar_path'], startsWith('${alice.id}/'));
        final updated = alice.read(currentUserProvider);
        expect(updated.avatarPath, startsWith('http'));
        expect(await _httpStatus(updated.avatarPath!), 200);

        // Invalid input is rejected by the database, not just the form.
        await expectLater(
          alice.backend.updateProfile(updated.copyWith(phone: 'call me')),
          _fails(),
        );

        // Duplicate registration is refused.
        await expectLater(
          cara.auth.signUp(
            name: 'Someone',
            email: alice.email,
            password: _password,
          ),
          throwsA(isA<AuthFailure>()),
        );
      });

      test('2. log in and load the dashboard', () async {
        // Signing in before verifying sends the user to verification.
        await bob.auth.signUp(
          name: bob.name,
          email: bob.email,
          password: _password,
        );
        final first = await _codeFor(bob.email, 'verification code');
        await expectLater(
          bob.auth.signIn(
            email: bob.email,
            password: _password,
            rememberMe: true,
          ),
          throwsA(
            isA<AuthFailure>().having(
              (e) => e.needsVerification,
              'verify',
              true,
            ),
          ),
        );
        expect(bob.read(authProvider).pendingEmail, bob.email);
        // Supabase may resend the same code; take whatever arrived last.
        String code = first;
        try {
          code = await _codeFor(bob.email, 'verification code');
        } catch (_) {}
        await bob.auth.verifyEmail(code);
        await bob.auth.signOut();
        expect(bob.read(authProvider).isSignedIn, isFalse);

        await expectLater(
          bob.auth.signIn(
            email: bob.email,
            password: 'wrong-pass-123',
            rememberMe: true,
          ),
          throwsA(
            isA<AuthFailure>().having(
              (e) => e.message,
              'message',
              'Incorrect email or password.',
            ),
          ),
        );
        await _signInWithCode(bob, bob.email, _password, rememberMe: true);
        await bob.refresh();
        final sync = bob.read(syncStatusProvider);
        expect(sync.loadedOnce, isTrue);
        expect(sync.error, isNull);
        expect(bob.read(currentUserProvider).name, bob.name);
        expect(bob.read(myTripsProvider), isEmpty);
        final money = bob.read(myMoneySummaryProvider);
        expect(money.totalSpentCents, 0);
        expect(money.pendingSettlements, 0);

        await register(cara);
      });

      test('3. create a trip', () async {
        final cover = await _png('cover');
        tripId = await alice.backend.createTrip(
          title: 'Journey to Sylhet',
          destination: 'Sylhet',
          description: 'Integration test trip',
          startDate: start,
          endDate: end,
          budgetCents: 3000050,
          visibility: TripVisibility.private,
          category: TripCategory.forest,
          coverStyle: 3,
          coverImagePath: cover,
          maxMembers: 6,
        );
        final trip = alice.read(tripByIdProvider(tripId))!;
        expect(trip.title, 'Journey to Sylhet');
        expect(trip.budgetCents, 3000050);
        expect(trip.maxMembers, 6);
        expect(trip.status, TripStatus.upcoming);
        expect(trip.coverImagePath, startsWith('http'));
        expect(await _httpStatus(trip.coverImagePath!), 200);
        expect(alice.read(myRoleProvider(tripId)), TripRole.owner);
        expect(alice.read(myTripsProvider).map((t) => t.id), contains(tripId));

        final row = await alice.db
            .from('trips')
            .select()
            .eq('id', tripId)
            .single();
        expect(paisaFrom(row['budget']), 3000050);

        // Server validation: end before start.
        await expectLater(
          alice.backend.createTrip(
            title: 'Bad dates',
            destination: 'Nowhere',
            description: '',
            startDate: end,
            endDate: start,
            budgetCents: 0,
            visibility: TripVisibility.private,
            category: TripCategory.city,
            coverStyle: 0,
          ),
          _fails(),
        );

        // Edit the trip.
        await alice.backend.updateTrip(
          trip.copyWith(
            description: 'Edited description',
            budgetCents: 3500000,
          ),
        );
        expect(alice.read(tripByIdProvider(tripId))!.budgetCents, 3500000);
      });

      test('4. invite members', () async {
        await alice.backend.inviteMember(
          tripId: tripId,
          email: bob.email,
          message: 'Join us!',
        );
        final invited = alice
            .read(tripMembershipsProvider(tripId))
            .where((m) => m.status == MembershipStatus.invited)
            .toList();
        expect(invited, hasLength(1));
        expect(invited.single.userId, bob.read(authProvider).userId);

        // Duplicate invitation is refused by the server.
        await expectLater(
          alice.backend.inviteMember(tripId: tripId, email: bob.email),
          _fails(),
        );
        // People without an account can be invited by email.
        final stranger = 'it-$run-stranger@example.com';
        await alice.backend.inviteMember(tripId: tripId, email: stranger);
        expect(
          alice.read(userByIdProvider(emailInviteeId(stranger)))?.email,
          stranger,
        );
        // A regular member (Cara is not one) cannot invite.
        await expectLater(
          cara.backend.inviteMember(
            tripId: tripId,
            email: 'x-$run@example.com',
          ),
          _fails(),
        );

        await bob.refresh();
        final mine = bob.read(myInvitationsProvider);
        expect(mine, hasLength(1));
        expect(bob.read(tripByIdProvider(tripId))?.title, 'Journey to Sylhet');
        expect(
          bob.read(notificationsProvider).map((n) => n.type),
          contains(NotificationType.invitation),
        );
      });

      test('5. accept an invitation and join a public trip', () async {
        final invitation = bob.read(myInvitationsProvider).single;
        await bob.backend.respondToInvitation(invitation, accept: true);
        expect(bob.read(myTripsProvider).map((t) => t.id), contains(tripId));
        expect(bob.read(myRoleProvider(tripId)), TripRole.member);
        await alice.refresh();
        expect(alice.read(activeMembersProvider(tripId)), hasLength(2));

        // Outsiders cannot see or change a private trip.
        await cara.refresh();
        expect(cara.read(tripByIdProvider(tripId)), isNull);
        final peek = await cara.db
            .from('expenses')
            .select()
            .eq('trip_id', tripId);
        expect(peek, isEmpty);
        await expectLater(
          cara.backend.addActivity(
            tripId: tripId,
            title: 'Sneaky',
            location: '',
            startsAt: start.add(const Duration(hours: 9)),
            type: ActivityType.other,
          ),
          _fails(),
        );

        // Public trip: discover in Explore, request, approve.
        publicTripId = await alice.backend.createTrip(
          title: 'Open Ratargul Day',
          destination: 'Ratargul',
          description: 'Anyone can ask to join',
          startDate: start,
          endDate: start,
          budgetCents: 500000,
          visibility: TripVisibility.public,
          category: TripCategory.forest,
          coverStyle: 1,
        );
        await cara.refresh();
        final explore = cara.read(exploreTripsProvider);
        expect(explore.map((t) => t.id), contains(publicTripId));
        expect(cara.read(tripMemberCountProvider(publicTripId)), 1);
        expect(
          cara.read(userByIdProvider(alice.id))?.name,
          alice.name,
          reason: 'owner name comes from explore_trips',
        );
        await cara.backend.requestToJoin(publicTripId, 'Can I come?');
        expect(
          cara.read(myMembershipProvider(publicTripId))?.status,
          MembershipStatus.requested,
        );
        await alice.refresh();
        final requests = alice.read(requestsToReviewProvider);
        expect(requests.map((r) => r.userId), contains(cara.id));
        await alice.backend.reviewJoinRequest(
          requests.firstWhere((r) => r.userId == cara.id),
          approve: true,
        );
        await cara.refresh();
        expect(
          cara.read(myTripsProvider).map((t) => t.id),
          contains(publicTripId),
        );

        // Role management: promote, then demote.
        final caraMember = alice
            .read(activeMembersProvider(publicTripId))
            .firstWhere((m) => m.userId == cara.id);
        await alice.backend.changeMemberRole(caraMember, TripRole.admin);
        expect(
          alice
              .read(activeMembersProvider(publicTripId))
              .firstWhere((m) => m.userId == cara.id)
              .role,
          TripRole.admin,
        );
        // Only the owner changes roles; an admin cannot.
        final aliceMember = cara
            .read(activeMembersProvider(publicTripId))
            .firstWhere((m) => m.userId == alice.id);
        await cara.refresh();
        await expectLater(
          cara.backend.changeMemberRole(aliceMember, TripRole.member),
          _fails(),
        );
      });

      test('6. plan the itinerary', () async {
        final id = await alice.backend.addActivity(
          tripId: tripId,
          title: 'Tea garden walk',
          location: 'Malnicherra',
          startsAt: start.add(const Duration(hours: 9)),
          endsAt: start.add(const Duration(hours: 11, minutes: 30)),
          type: ActivityType.sightseeing,
          estimatedCostCents: 50025,
        );
        var item = alice.read(itineraryItemProvider(id))!;
        expect(item.startsAt, start.add(const Duration(hours: 9)));
        expect(item.endsAt, start.add(const Duration(hours: 11, minutes: 30)));
        expect(item.estimatedCostCents, 50025);

        final bobs = await bob.backend.addActivity(
          tripId: tripId,
          title: 'Lunch',
          location: 'Panshi',
          startsAt: start.add(const Duration(hours: 13)),
          type: ActivityType.food,
        );

        // Move Alice's activity to the next day.
        final nextDay = start.add(
          const Duration(days: 1, hours: 14, minutes: 30),
        );
        await alice.backend.updateActivity(
          item.copyWith(startsAt: nextDay, clearEndsAt: true),
        );
        item = alice.read(itineraryItemProvider(id))!;
        expect(item.startsAt, nextDay);
        expect(item.endsAt, isNull);

        // A member cannot edit someone else's activity.
        await bob.refresh();
        await expectLater(
          bob.backend.updateActivity(
            bob.read(itineraryItemProvider(id))!.copyWith(title: 'Hijacked'),
          ),
          _fails(),
        );
        // Dates outside the trip are refused by the database.
        await expectLater(
          alice.backend.addActivity(
            tripId: tripId,
            title: 'Too late',
            location: '',
            startsAt: end.add(const Duration(days: 3, hours: 9)),
            type: ActivityType.other,
          ),
          _fails(),
        );

        // The owner turns off "members can add itinerary": enforced.
        final trip = alice.read(tripByIdProvider(tripId))!;
        await alice.backend.updateTrip(
          trip.copyWith(memberCanAddItinerary: false),
        );
        await expectLater(
          bob.backend.addActivity(
            tripId: tripId,
            title: 'Blocked',
            location: '',
            startsAt: start.add(const Duration(hours: 18)),
            type: ActivityType.other,
          ),
          _fails(),
        );
        await alice.backend.updateTrip(
          alice
              .read(tripByIdProvider(tripId))!
              .copyWith(memberCanAddItinerary: true),
        );

        // The owner can delete a member's activity.
        await alice.refresh();
        await alice.backend.deleteActivity(bobs);
        expect(alice.read(itineraryItemProvider(bobs)), isNull);
        expect(alice.read(tripItineraryProvider(tripId)), hasLength(1));
      });

      Expense expenseOf(_App a, String id) => a.read(expenseByIdProvider(id))!;

      late String hotelId;

      test('7. add an expense with a receipt', () async {
        final receipt = await _png('receipt');
        hotelId = await alice.backend.createExpense(
          tripId: tripId,
          title: 'Hotel',
          amountCents: 100001,
          category: ExpenseCategory.accommodation,
          paidBy: alice.id,
          date: start,
          splitMethod: SplitMethod.equal,
          shares: {alice.id: 0, bob.id: 0},
          receiptPath: receipt,
        );
        final hotel = expenseOf(alice, hotelId);
        expect(hotel.amountCents, 100001);
        expect(hotel.shares.values.fold(0, (a, b) => a + b), 100001);
        expect(hotel.shares.values.toSet(), {50001, 50000});
        expect(hotel.receiptPath, startsWith('http'));
        expect(await _httpStatus(hotel.receiptPath!), 200);

        await bob.refresh();
        expect(expenseOf(bob, hotelId).title, 'Hotel');
        expect(
          bob.read(notificationsProvider).map((n) => n.type),
          contains(NotificationType.expense),
        );
      });

      late String busId;

      test('8. split by amount, percentage and selected members', () async {
        // Custom amounts.
        busId = await bob.backend.createExpense(
          tripId: tripId,
          title: 'Bus',
          amountCents: 100000,
          category: ExpenseCategory.transport,
          paidBy: bob.id,
          date: start,
          splitMethod: SplitMethod.custom,
          shares: {alice.id: 30050, bob.id: 69950},
        );
        expect(expenseOf(bob, busId).shares, {alice.id: 30050, bob.id: 69950});

        // Percentages: the server's rounding must match the app's.
        final percents = {alice.id: 33.333, bob.id: 66.667};
        final dinnerId = await alice.backend.createExpense(
          tripId: tripId,
          title: 'Dinner',
          amountCents: 10000,
          category: ExpenseCategory.food,
          paidBy: alice.id,
          date: start,
          splitMethod: SplitMethod.percentage,
          shares: SplitCalculator.percentage(10000, percents),
          percents: percents,
        );
        final dinner = expenseOf(alice, dinnerId);
        expect(dinner.shares, SplitCalculator.percentage(10000, percents));
        expect(dinner.percents[alice.id], closeTo(33.333, 0.0005));

        // Selected members only.
        final snacksId = await alice.backend.createExpense(
          tripId: tripId,
          title: 'Snacks',
          amountCents: 9999,
          category: ExpenseCategory.food,
          paidBy: alice.id,
          date: start,
          splitMethod: SplitMethod.equal,
          shares: {bob.id: 0},
        );
        expect(expenseOf(alice, snacksId).shares, {bob.id: 9999});

        // Invalid totals are rejected by the server.
        await expectLater(
          alice.backend.createExpense(
            tripId: tripId,
            title: 'Wrong total',
            amountCents: 100000,
            category: ExpenseCategory.other,
            paidBy: alice.id,
            date: start,
            splitMethod: SplitMethod.custom,
            shares: {alice.id: 10000, bob.id: 10000},
          ),
          _fails(),
        );
        await expectLater(
          alice.backend.createExpense(
            tripId: tripId,
            title: 'Wrong percent',
            amountCents: 100000,
            category: ExpenseCategory.other,
            paidBy: alice.id,
            date: start,
            splitMethod: SplitMethod.percentage,
            shares: const {},
            percents: {alice.id: 40, bob.id: 50},
          ),
          _fails(),
        );
        // Someone outside the trip cannot be a participant.
        await expectLater(
          alice.backend.createExpense(
            tripId: tripId,
            title: 'Outsider',
            amountCents: 1000,
            category: ExpenseCategory.other,
            paidBy: alice.id,
            date: start,
            splitMethod: SplitMethod.equal,
            shares: {cara.id: 0},
          ),
          _fails(),
        );

        // Update: new amount and split.
        await bob.backend.updateExpense(
          expenseOf(bob, busId).copyWith(
            amountCents: 120000,
            shares: {alice.id: 60000, bob.id: 60000},
          ),
        );
        expect(expenseOf(bob, busId).amountCents, 120000);
        expect(expenseOf(bob, busId).shares, {alice.id: 60000, bob.id: 60000});

        // Delete.
        await alice.backend.deleteExpense(snacksId);
        expect(alice.read(expenseByIdProvider(snacksId)), isNull);
        final gone = await alice.db
            .from('expenses')
            .select()
            .eq('id', snacksId);
        expect(gone, isEmpty);
      });

      void expectBalancesMatchServer(_App a) {
        final server = a.read(serverBalancesProvider)[tripId]!;
        final client = BalanceCalculator.balances(
          memberIds: a
              .read(activeMembersProvider(tripId))
              .map((m) => m.userId)
              .toList(),
          expenses: a.read(tripExpensesProvider(tripId)),
          settlements: a.read(tripSettlementsProvider(tripId)),
        );
        expect(server.fold(0, (s, b) => s + b.netCents), 0);
        for (final b in client) {
          final s = server.firstWhere((x) => x.userId == b.userId);
          expect(s.netCents, b.netCents, reason: 'net for ${b.userId}');
          expect(s.paidCents, b.paidCents);
          expect(s.shareCents, b.shareCents);
        }
      }

      test('9. balances: server and app agree', () async {
        await alice.refresh();
        expectBalancesMatchServer(alice);
        // Hotel 1000.01 (A paid, ~half each), Bus 1200 (B paid, half each),
        // Dinner 100 (A paid, 33.33 / 66.67).
        final mine = alice.read(myTripBalanceProvider(tripId))!;
        final expectedPaid = 100001 + 10000;
        expect(mine.paidCents, expectedPaid);

        final rpc = (await alice.db.rpc<dynamic>(
          'suggest_settlements',
          params: {'p_trip_id': tripId},
        ) as List).cast<Map<String, dynamic>>();
        final local = alice.read(tripSuggestionsProvider(tripId));
        expect(rpc, hasLength(local.length));
        for (var i = 0; i < rpc.length; i++) {
          expect(rpc[i]['from_user_id'], local[i].fromUserId);
          expect(rpc[i]['to_user_id'], local[i].toUserId);
          expect(paisaFrom(rpc[i]['amount']), local[i].amountCents);
        }
      });

      test('10. record and confirm settlements', () async {
        final suggestion = alice.read(tripSuggestionsProvider(tripId)).single;
        final debtor = suggestion.fromUserId == bob.id ? bob : alice;
        final creditor = debtor == bob ? alice : bob;
        final owed = suggestion.amountCents;
        final half = owed ~/ 2;

        // 1) Disputed payment leaves balances unchanged.
        await debtor.refresh();
        final disputedId = await debtor.backend.recordSettlement(
          tripId: tripId,
          fromUserId: debtor.id,
          toUserId: creditor.id,
          amountCents: half,
          method: 'bKash',
          note: 'first try',
        );
        expect(
          debtor.read(settlementByIdProvider(disputedId))!.status,
          SettlementStatus.pending,
        );
        await creditor.refresh();
        await creditor.backend.respondToSettlement(disputedId, confirm: false);
        expect(
          creditor.read(settlementByIdProvider(disputedId))!.status,
          SettlementStatus.rejected,
        );
        expect(
          creditor.read(settlementByIdProvider(disputedId))!.method,
          'bKash',
        );
        expect(creditor.read(myTripBalanceProvider(tripId))!.netCents, owed);
        // Only the receiver can confirm.
        final pendingId = await debtor.backend.recordSettlement(
          tripId: tripId,
          fromUserId: debtor.id,
          toUserId: creditor.id,
          amountCents: half,
          method: 'Cash',
        );
        await expectLater(
          debtor.backend.respondToSettlement(pendingId, confirm: true),
          _fails(),
        );
        // A resolved payment cannot be changed again.
        await expectLater(
          creditor.backend.respondToSettlement(disputedId, confirm: true),
          _fails(),
        );

        // 2) Confirmed by the receiver.
        await creditor.refresh();
        await creditor.backend.respondToSettlement(pendingId, confirm: true);
        expect(
          creditor.read(myTripBalanceProvider(tripId))!.netCents,
          owed - half,
        );

        // 3) Recorded by the receiver: confirmed at once.
        final restId = await creditor.backend.recordSettlement(
          tripId: tripId,
          fromUserId: debtor.id,
          toUserId: creditor.id,
          amountCents: owed - half,
          method: 'Bank transfer',
        );
        expect(
          creditor.read(settlementByIdProvider(restId))!.status,
          SettlementStatus.confirmed,
        );
        for (final b in creditor.read(tripBalancesProvider(tripId))) {
          expect(b.netCents, 0, reason: 'everyone settled');
        }
        expect(creditor.read(tripSuggestionsProvider(tripId)), isEmpty);
        expectBalancesMatchServer(creditor);
        expect(
          creditor.read(tripSettlementsProvider(tripId)),
          hasLength(3),
          reason: 'history keeps every record',
        );
      });

      test('11. reports and notifications use real data', () async {
        await alice.refresh();
        final summary = (await alice.db.rpc<dynamic>(
          'my_money_summary',
        ) as List).cast<Map<String, dynamic>>().single;
        final app = alice.read(myMoneySummaryProvider);
        expect(paisaFrom(summary['total_paid']), app.myPaidCents);
        expect(paisaFrom(summary['total_share']), app.myShareCents);
        expect(paisaFrom(summary['owed_to_me']), app.owedToMeCents);
        expect(paisaFrom(summary['i_owe']), app.iOweCents);

        final categories =
            (await alice.db
                    .from('trip_category_totals')
                    .select()
                    .eq('trip_id', tripId))
                .cast<Map<String, dynamic>>();
        final local = <String, int>{};
        for (final e in alice.read(tripExpensesProvider(tripId))) {
          local[e.category.name] =
              (local[e.category.name] ?? 0) + e.amountCents;
        }
        expect({
          for (final c in categories)
            c['category'] as String: paisaFrom(c['total']),
        }, local);

        // Notifications: mark one read, then all, then delete one.
        await bob.refresh();
        final unread = bob
            .read(notificationsProvider)
            .where((n) => !n.isRead)
            .toList();
        expect(unread, isNotEmpty);
        await bob.backend.markNotificationRead(unread.first.id);
        final row = await bob.db
            .from('notifications')
            .select('read_at')
            .eq('id', unread.first.id)
            .single();
        expect(row['read_at'], isNotNull);
        await bob.backend.markAllNotificationsRead();
        await bob.refresh();
        expect(bob.read(unreadNotificationCountProvider), 0);
        final victim = bob.read(notificationsProvider).first.id;
        await bob.backend.deleteNotification(victim);
        await bob.refresh();
        expect(
          bob.read(notificationsProvider).map((n) => n.id),
          isNot(contains(victim)),
        );

        // Notification preferences are stored on the account.
        await bob.backend.updateNotificationPrefs({'expenses': false});
        final prefs = await bob.db
            .from('notification_preferences')
            .select('expenses')
            .eq('user_id', bob.id)
            .single();
        expect(prefs['expenses'], isFalse);
      });

      test(
        '12. trip lifecycle, log out, log in and reset the password',
        () async {
          // Only the owner deletes; members cannot.
          await expectLater(bob.backend.deleteTrip(tripId), _fails());
          await alice.backend.setTripArchived(publicTripId, true);
          expect(
            alice.read(tripByIdProvider(publicTripId))!.isArchived,
            isTrue,
          );
          await alice.backend.setTripArchived(publicTripId, false);
          await alice.backend.setTripCancelled(publicTripId, true);
          expect(
            alice.read(tripByIdProvider(publicTripId))!.status,
            TripStatus.cancelled,
          );
          await alice.backend.deleteTrip(publicTripId);
          expect(alice.read(tripByIdProvider(publicTripId)), isNull);

          // Bob can leave once his balance is settled.
          await bob.backend.leaveTrip(tripId);
          expect(
            bob.read(myTripsProvider).map((t) => t.id),
            isNot(contains(tripId)),
          );

          // Log out clears the session and every cached record.
          await alice.auth.signOut();
          expect(alice.read(authProvider).isSignedIn, isFalse);
          expect(alice.db.auth.currentSession, isNull);
          expect(alice.read(tripsProvider), isEmpty);
          expect(alice.read(expensesProvider), isEmpty);

          // Log in again: the data comes back from the server.
          await _signInWithCode(
            alice,
            alice.email,
            _password,
            rememberMe: false,
          );
          await alice.refresh();
          expect(
            alice.read(tripByIdProvider(tripId))?.title,
            'Journey to Sylhet',
          );
          expect(alice.read(expenseByIdProvider(hotelId))?.amountCents, 100001);

          // Password reset with an emailed code.
          await alice.auth.sendPasswordReset(alice.email);
          final code = await _codeFor(
            alice.email,
            'Reset your TripMate password',
          );
          await alice.auth.resetPassword(_newPassword, code: code);
          expect(alice.read(authProvider).isSignedIn, isFalse);
          await expectLater(
            alice.auth.signIn(
              email: alice.email,
              password: _password,
              rememberMe: true,
            ),
            throwsA(isA<AuthFailure>()),
          );
          await _signInWithCode(
            alice,
            alice.email,
            _newPassword,
            rememberMe: true,
          );
          expect(alice.read(authProvider).isSignedIn, isTrue);
        },
      );

      test('13. email code verification: delivery, errors, resend, '
          'access', () async {
        final dave = _App('it-$run-dave@example.com', 'Dave Journey');
        SharedPreferences.setMockInitialValues({});
        await dave.start(await SharedPreferences.getInstance());
        addTearDown(dave.dispose);
        const subject = 'verification code';

        // Register: the code goes to exactly the address typed, and to no one
        // else (no admin copy, no CC/BCC).
        await dave.auth.signUp(
          name: dave.name,
          email: dave.email,
          password: _password,
        );
        expect(dave.read(authProvider).pendingEmail, dave.email);
        expect(dave.read(authProvider).isSignedIn, isFalse);
        expect(dave.db.auth.currentSession, isNull);
        var mails = await _waitForMail(dave.email, subject, 0);
        expect(mails.single.to, [dave.email.toLowerCase()]);
        final firstCode = mails.first.code;

        // Wrong, malformed and empty codes are refused with clear messages.
        await expectLater(
          dave.auth.verifyEmail(firstCode == '000000' ? '111111' : '000000'),
          throwsA(
            isA<AuthFailure>().having(
              (e) => e.message,
              'message',
              contains('wrong or has expired'),
            ),
          ),
        );
        for (final bad in ['', '12345', '12a456', '1234567']) {
          await expectLater(
            dave.auth.verifyEmail(bad),
            throwsA(isA<AuthFailure>()),
            reason: bad,
          );
        }
        expect(dave.read(authProvider).isSignedIn, isFalse);

        // No dashboard without verification: password sign-in is refused,
        // no session is created, and the database returns nothing.
        await expectLater(
          dave.auth.signIn(
            email: dave.email,
            password: _password,
            rememberMe: true,
          ),
          throwsA(
            isA<AuthFailure>().having(
              (e) => e.needsVerification,
              'needsVerification',
              isTrue,
            ),
          ),
        );
        expect(dave.read(authProvider).isSignedIn, isFalse);
        expect(dave.db.auth.currentSession, isNull);
        // Without a verified session the database refuses outright.
        for (final table in ['trips', 'profiles', 'expenses']) {
          await expectLater(
            dave.db.from(table).select('id'),
            throwsA(
              isA<PostgrestException>().having((e) => e.code, 'code', '42501'),
            ),
            reason: table,
          );
        }

        // Resend: a new code arrives and earlier codes stop working, which
        // is how an expired code behaves.
        // (Sign-in also tried to send a fresh code; it may have been
        // rate-limited, which the app deliberately ignores.)
        await Future<void>.delayed(const Duration(seconds: 2)); // rate limit
        final before = (await _mails(dave.email, subject)).length;
        await dave.auth.resendVerification();
        mails = await _waitForMail(dave.email, subject, before);
        expect(
          mails.every((m) => m.to.single == dave.email.toLowerCase()),
          isTrue,
        );
        final newCode = mails.first.code;
        if (newCode != firstCode) {
          await expectLater(
            dave.auth.verifyEmail(firstCode),
            throwsA(isA<AuthFailure>()),
          );
        }

        // The right code: Supabase confirms the email and opens a session.
        await dave.auth.verifyEmail(newCode);
        expect(dave.read(authProvider).isSignedIn, isTrue);
        final session = dave.db.auth.currentSession;
        expect(session, isNotNull);
        expect(session!.user.email, dave.email.toLowerCase());
        expect(session.user.emailConfirmedAt, isNotNull);
        expect(
          dave.read(sharedPreferencesProvider).getString(PrefKeys.pendingEmail),
          isNull,
        );
        await dave.refresh();
        expect(dave.read(currentUserProvider).name, dave.name);
        expect(await dave.db.from('profiles').select('id'), isNotEmpty);

        // Log out, then log in again with the password.
        await dave.auth.signOut();
        expect(dave.read(authProvider).isSignedIn, isFalse);
        await _signInWithCode(dave, dave.email, _password, rememberMe: false);
        expect(dave.read(authProvider).isSignedIn, isTrue);
        await dave.auth.signOut();
      });

      test('14. data and session survive an app restart', () async {
        // What supabase_flutter writes to device storage on a real phone.
        final saved = jsonEncode(alice.db.auth.currentSession!.toJson());
        final aliceId = alice.id;

        // "Kill" the app: a new client and a new, empty provider container,
        // as after a cold start. Nothing is shared with the old instance.
        // The device also remembers which sign-in passed the email code.
        SharedPreferences.setMockInitialValues({
          PrefKeys.rememberMe: true,
          PrefKeys.loginVerifiedSession: AuthController.sessionIdOf(
            alice.db.auth.currentSession!,
          )!,
        });
        final prefs = await SharedPreferences.getInstance();
        final restarted = _App(alice.email, alice.name);
        await restarted.start(prefs);
        addTearDown(restarted.dispose);
        expect(restarted.read(tripsProvider), isEmpty);

        // Startup restores the stored session, as Supabase.initialize does.
        await restarted.db.auth.recoverSession(saved);
        restarted.c.invalidate(authProvider);
        expect(restarted.read(authProvider).userId, aliceId);

        // Everything comes back from the database, not from memory.
        await restarted.refresh();
        expect(
          restarted.read(tripByIdProvider(tripId))?.title,
          'Journey to Sylhet',
        );
        expect(
          restarted.read(expenseByIdProvider(hotelId))?.amountCents,
          100001,
        );
        expect(restarted.read(tripItineraryProvider(tripId)), isNotEmpty);
        expect(restarted.read(tripSettlementsProvider(tripId)), isNotEmpty);
        expect(restarted.read(serverBalancesProvider)[tripId], isNotNull);

        // A change made after the restart is stored on the server too.
        final t = restarted.read(tripByIdProvider(tripId))!;
        await restarted.backend.updateTrip(
          t.copyWith(description: 'Edited after restart'),
        );
        final row = await restarted.db
            .from('trips')
            .select('description')
            .eq('id', tripId)
            .single();
        expect(row['description'], 'Edited after restart');
      });

      test('15. Explore Bangladesh: guides, favourites, history, sharing, '
          'itinerary', () async {
        final repo = alice.read(exploreRepositoryProvider);
        expect(repo, isA<SupabaseExploreRepository>());

        // Published content comes from the database, not the bundle, and
        // matches what demo mode shows.
        final catalog = await alice.c.read(exploreCatalogProvider.future);
        final bundled = DemoExploreRepository.bundledCatalog();
        expect(
          catalog.destinations.map((d) => d.id).toSet(),
          bundled.destinations.map((d) => d.id).toSet(),
        );
        expect(catalog.categories, hasLength(9));
        final coxs = catalog.byId('coxs-bazar')!;
        expect(coxs.introduction, bundled.byId('coxs-bazar')!.introduction);
        expect(coxs.photos.length, bundled.byId('coxs-bazar')!.photos.length);
        expect(coxs.attractions.map((a) => a.name), contains('Laboni Beach'));
        expect(coxs.travelGuide('best_time'), isNotNull);
        expect(coxs.safety, isNotEmpty);
        expect(catalog.source(coxs.introSourceId)?.publisher, 'Wikipedia');

        // Content is read-only for users.
        final edited = await alice.db
            .from('explore_destinations')
            .update({'name': 'Hacked'})
            .eq('id', 'jaflong')
            .select();
        expect(edited, isEmpty);

        // Favourites: saved on the server, private to each user.
        final saved = alice.c.read(exploreSavedProvider.notifier);
        await alice.c.read(exploreSavedProvider.future);
        await saved.toggle('jaflong');
        expect(await repo.loadSaved(), ['jaflong']);
        expect(await bob.read(exploreRepositoryProvider).loadSaved(), isEmpty);
        await saved.toggle('jaflong');
        expect(await repo.loadSaved(), isEmpty);

        // Recently viewed, newest first.
        await repo.recordView('kuakata');
        await repo.recordView('sylhet');
        await repo.recordView('kuakata');
        expect(await repo.loadRecent(), ['kuakata', 'sylhet']);

        // Share with the members of a trip; they are notified.
        final exploreTrip = await alice.backend.createTrip(
          title: 'Explore journey',
          destination: 'Sylhet',
          description: '',
          startDate: start,
          endDate: end,
          budgetCents: 0,
          visibility: TripVisibility.private,
          category: TripCategory.adventure,
          coverStyle: 1,
        );
        await alice.backend.inviteMember(tripId: exploreTrip, email: bob.email);
        await bob.refresh();
        await bob.backend.respondToInvitation(
          bob.read(myInvitationsProvider).single,
          accept: true,
        );
        await repo.shareWithTrip(
          tripId: exploreTrip,
          destinationId: 'jaflong',
          note: 'Day trip?',
        );
        expect((await repo.loadShares('jaflong')).single.note, 'Day trip?');
        await bob.refresh();
        expect(
          bob
              .read(notificationsProvider)
              .where((n) => n.tripId == exploreTrip)
              .map((n) => n.title),
          contains(contains('shared Jaflong')),
        );
        expect(
          await bob.read(exploreRepositoryProvider).loadShares('jaflong'),
          hasLength(1),
        );
        // Cara is not a member: she cannot see or share to the trip.
        final caraRepo = cara.read(exploreRepositoryProvider);
        expect(await caraRepo.loadShares('jaflong'), isEmpty);
        await expectLater(
          caraRepo.shareWithTrip(tripId: exploreTrip, destinationId: 'sylhet'),
          throwsA(isA<BackendFailure>()),
        );

        // Attractions go into the itinerary through the existing backend.
        final ramu = coxs.attraction('ramu')!;
        final activityId = await alice.backend.addActivity(
          tripId: exploreTrip,
          title: ramu.name,
          location: '${ramu.name}, ${coxs.district}',
          startsAt: DateTime(start.year, start.month, start.day, 9),
          type: ActivityType.sightseeing,
          notes: 'Added from the Explore Bangladesh guide',
        );
        await bob.refresh();
        expect(
          bob.read(tripItineraryProvider(exploreTrip)).map((i) => i.id),
          contains(activityId),
        );
      });

      test(
        '16. guests browse public tours; booking needs an account',
        () async {
          // Alice publishes a Public tour with an itinerary (and a note that
          // must stay private), and keeps a Private one.
          final listed = await alice.backend.createTrip(
            title: 'Guest Lawachara Walk',
            destination: 'Srimangal',
            description: 'Open to everyone',
            startDate: start,
            endDate: end,
            budgetCents: 300000,
            visibility: TripVisibility.public,
            category: TripCategory.forest,
            coverStyle: 2,
          );
          final hidden = await alice.backend.createTrip(
            title: 'Guest Hidden Hills',
            destination: 'Bandarban',
            description: 'Friends only',
            startDate: start,
            endDate: end,
            budgetCents: 0,
            visibility: TripVisibility.private,
            category: TripCategory.mountain,
            coverStyle: 0,
          );
          await alice.backend.addActivity(
            tripId: listed,
            title: 'Forest trail',
            location: 'Lawachara',
            startsAt: DateTime(start.year, start.month, start.day, 9),
            type: ActivityType.sightseeing,
            notes: 'Guide phone 01711111111',
          );

          // A fresh app that never signs in: a guest.
          final guest = _App('guest-$run@example.com', 'Guest');
          SharedPreferences.setMockInitialValues({});
          await guest.start(await SharedPreferences.getInstance());
          try {
            expect(guest.read(authProvider).isSignedIn, isFalse);
            await guest.refresh();
            expect(guest.read(syncStatusProvider).error, isNull);

            // 3–4. Public tours, their itinerary and organiser name.
            final ids = guest.read(exploreTripsProvider).map((t) => t.id);
            expect(ids, contains(listed));
            expect(ids, isNot(contains(hidden)));
            expect(guest.read(tripByIdProvider(hidden)), isNull);
            expect(guest.read(canViewTripProvider(listed)), isTrue);
            final plan = guest.read(tripItineraryProvider(listed));
            expect(plan.map((i) => i.title), contains('Forest trail'));
            expect(
              plan.every((i) => i.notes.isEmpty),
              isTrue,
              reason: 'itinerary notes are not shared with guests',
            );
            expect(guest.read(userByIdProvider(alice.id))?.name, alice.name);
            // No personal data at all.
            for (final p in [
              membersProvider,
              expensesProvider,
              notificationsProvider,
              bookingsProvider,
            ]) {
              expect(guest.read(p), isEmpty);
            }

            // Explore Bangladesh content loads for guests.
            final catalog = await guest.c.read(exploreCatalogProvider.future);
            expect(catalog.destinations, isNotEmpty);
            expect(catalog.byId('coxs-bazar')?.nameBn, isNotNull);
            expect(await guest.c.read(exploreSavedProvider.future), isEmpty);

            // 6. Direct API access to protected data is refused.
            for (final table in [
              'trips',
              'trip_bookings',
              'profiles',
              'trip_members',
            ]) {
              await expectLater(
                guest.db.from(table).select(),
                throwsA(isA<PostgrestException>()),
                reason: table,
              );
            }

            // 7. A guest cannot book, even by calling the API directly.
            await expectLater(
              guest.backend.submitBooking(
                BookingRequest(
                  tripId: listed,
                  fullName: 'Guest Person',
                  phone: '01712345678',
                  email: 'guest@example.com',
                  participants: 1,
                  preferredDate: start,
                  clientToken: '44444444-4444-4444-8444-444444444444',
                ),
              ),
              throwsA(isA<BackendFailure>()),
            );

            // 9–10. After signing in on the same app, booking works and the
            // person's own data loads.
            await _signInWithCode(
              guest,
              cara.email,
              _password,
              rememberMe: false,
            );
            await guest.refresh();
            expect(guest.read(authProvider).isSignedIn, isTrue);
            final booking = await guest.backend.submitBooking(
              BookingRequest(
                tripId: listed,
                fullName: cara.name,
                phone: '01712345678',
                email: cara.email,
                participants: 2,
                preferredDate: start,
                message: 'From guest browsing',
                clientToken: '55555555-5555-4555-8555-555555555555',
              ),
            );
            expect(booking.status, BookingStatus.pending);
            expect(booking.phone, '+8801712345678');
            await alice.refresh();
            expect(
              alice.read(tripBookingsProvider(listed)).map((b) => b.id),
              contains(booking.id),
            );
          } finally {
            await guest.dispose();
          }
        },
      );

      test('17. login email code: sent, required, checked by the server', () async {
        const subject = 'Your TripMate sign-in code';
        final fiona = _App('it-$run-fiona@example.com', 'Fiona Journey');
        SharedPreferences.setMockInitialValues({});
        await fiona.start(await SharedPreferences.getInstance());
        addTearDown(fiona.dispose);
        await register(fiona);
        await fiona.auth.signOut();

        // 1. A correct password opens a code challenge, not the app.
        await fiona.auth.signIn(
          email: fiona.email,
          password: _password,
          rememberMe: false,
        );
        expect(fiona.auth.loginCodeIssue, isNull);
        expect(fiona.read(authProvider).isSignedIn, isFalse);
        expect(fiona.read(authProvider).loginEmail, fiona.email);
        expect(
          fiona.auth.loginCodeExpiresAt!.difference(DateTime.now()).inSeconds,
          inInclusiveRange(240, 300),
        );

        // 2. The code goes to the registered address only, with expiry and
        // a security notice.
        final mails = await _mails(fiona.email, subject);
        expect(mails, hasLength(1));
        expect(mails.single.to, [fiona.email.toLowerCase()]);
        final code = mails.single.code;
        final full = await _messageText(mails.single.id);
        expect(full, contains('5 minutes'));
        expect(full, contains('ignore this email'));

        // 10. The password-only session cannot read or change anything.
        await expectLater(
          fiona.db.from('trips').select(),
          throwsA(
            isA<PostgrestException>().having((e) => e.code, 'code', '42501'),
          ),
        );
        await expectLater(
          fiona.db.from('profiles').select(),
          throwsA(isA<PostgrestException>()),
        );
        await fiona.refresh();
        expect(
          fiona
              .read(usersProvider)
              .where((u) => u.id == fiona.db.auth.currentUser!.id),
          isEmpty,
        );
        // ... while public browsing keeps working (12).
        await fiona.db.rpc('guest_explore_trips');

        // 3. Asking again at once is refused; the response never holds a code.
        await expectLater(
          fiona.auth.resendLoginCode(),
          throwsA(
            isA<AuthFailure>().having(
              (f) => f.retryAfter,
              'retryAfter',
              isNotNull,
            ),
          ),
        );
        try {
          await fiona.db.functions.invoke('login-code');
          fail('a second code within 60 seconds must be refused');
        } on FunctionException catch (e) {
          expect(e.status, 429);
          expect(jsonEncode(e.details), isNot(contains(code)));
          expect((e.details as Map).containsKey('code'), isFalse);
        }

        // 5. A wrong code is refused.
        final wrong = ((int.parse(code) + 1) % 1000000).toString().padLeft(
          6,
          '0',
        );
        await expectLater(
          fiona.auth.verifyLogin(wrong),
          throwsA(
            isA<AuthFailure>().having(
              (f) => f.message,
              'message',
              'That code is incorrect. 4 attempts left.',
            ),
          ),
        );
        expect(fiona.read(authProvider).isSignedIn, isFalse);

        // 4. The right code signs in and the person's data loads.
        await fiona.auth.verifyLogin(code);
        expect(fiona.read(authProvider).isSignedIn, isTrue);
        await fiona.refresh();
        expect(await fiona.db.from('profiles').select('id'), isNotEmpty);

        // 7. The used code does not open another sign-in session.
        final other = _App(fiona.email, fiona.name);
        SharedPreferences.setMockInitialValues({});
        await other.start(await SharedPreferences.getInstance());
        addTearDown(other.dispose);
        await other.db.auth.signInWithPassword(
          email: fiona.email,
          password: _password,
        );
        final reuse = await other.db.rpc(
          'verify_login_code',
          params: {'p_code': code},
        );
        expect((reuse as Map)['status'], 'no_code');
        await expectLater(
          other.db.from('trips').select(),
          throwsA(isA<PostgrestException>()),
        );

        // A restarted app on the verified phone asks the server and stays
        // signed in, even without its local note.
        final saved = jsonEncode(fiona.db.auth.currentSession!.toJson());
        final again = _App(fiona.email, fiona.name);
        SharedPreferences.setMockInitialValues({});
        await again.start(await SharedPreferences.getInstance());
        addTearDown(again.dispose);
        await again.db.auth.recoverSession(saved);
        again.c.invalidate(authProvider);
        again.read(authProvider);
        for (var i = 0; i < 40 && !again.read(authProvider).isSignedIn; i++) {
          await Future<void>.delayed(const Duration(milliseconds: 100));
        }
        expect(again.read(authProvider).isSignedIn, isTrue);
      });

      test(
        '18. trip community: request, approval, live group chat, access',
        () async {
          // Fresh people, each on their own phone.
          final gina = _App('it-$run-gina@example.com', 'Gina Journey');
          final hari = _App('it-$run-hari@example.com', 'Hari Journey');
          final ivy = _App('it-$run-ivy@example.com', 'Ivy Journey');
          final jon = _App('it-$run-jon@example.com', 'Jon Journey');
          for (final a in [gina, hari, ivy, jon]) {
            SharedPreferences.setMockInitialValues({});
            await a.start(await SharedPreferences.getInstance());
            addTearDown(a.dispose);
            await register(a);
          }

          // Alice publishes a Public trip with room for 3 (her + 2).
          final tripId = await alice.backend.createTrip(
            title: 'Community Kaptai Lake',
            destination: 'Rangamati',
            description: 'Boats and hills',
            startDate: start,
            endDate: end,
            budgetCents: 500000,
            visibility: TripVisibility.public,
            category: TripCategory.mountain,
            coverStyle: 1,
          );
          final trip = alice.read(tripByIdProvider(tripId))!;
          await alice.backend.updateTrip(trip.copyWith(maxMembers: 3));

          BookingRequest req(_App a, {int participants = 1}) => BookingRequest(
            tripId: tripId,
            fullName: a.name,
            phone: '01712345678',
            email: a.email,
            participants: participants,
            preferredDate: start,
            message: 'Count me in',
            clientToken: newClientToken(),
          );

          // 5. Gina asks to join: pending, not a member, no chat.
          await gina.refresh();
          expect(gina.read(tripByIdProvider(tripId)), isNotNull);
          final ginaBooking = await gina.backend.submitBooking(req(gina));
          expect(ginaBooking.status, BookingStatus.pending);
          await gina.refresh();
          expect(gina.read(myRoleProvider(tripId)), isNull);
          // 6. A second pending request is refused.
          await expectLater(
            gina.backend.submitBooking(req(gina)),
            throwsA(isA<BackendFailure>()),
          );
          // 12. Pending: reads nothing and cannot post.
          expect(
            await gina.db.from('trip_messages').select().eq('trip_id', tripId),
            isEmpty,
          );
          await expectLater(
            gina.backend.sendMessage(tripId, 'let me in'),
            throwsA(isA<BackendFailure>()),
          );
          // Asking for more places than are left is refused.
          await expectLater(
            hari.backend.submitBooking(req(hari, participants: 3)),
            throwsA(
              isA<BackendFailure>().having(
                (f) => f.message,
                'message',
                contains('Only 2 places left'),
              ),
            ),
          );

          // 7. Alice is notified, without contact details in the text.
          await alice.refresh();
          final note = alice
              .read(notificationsProvider)
              .firstWhere(
                (n) => n.tripId == tripId && n.title == 'New booking request',
              );
          expect(note.body, isNot(contains('01712345678')));

          // 8/10. Alice accepts: Gina becomes an active member.
          final pending = alice.read(tripBookingsProvider(tripId)).single;
          expect(pending.phone, '+8801712345678');
          await alice.backend.reviewBooking(pending, BookingStatus.confirmed);
          await gina.refresh();
          expect(gina.read(myRoleProvider(tripId)), TripRole.member);
          expect(gina.read(myTripsProvider).map((t) => t.id), contains(tripId));
          expect(
            gina
                .read(notificationsProvider)
                .any(
                  (n) => n.tripId == tripId && n.title == 'Booking confirmed',
                ),
            isTrue,
          );

          // 13. Live chat between Alice and Gina (Supabase Realtime), while
          // Jon, who is not a member, listens to the same trip.
          await gina.backend.loadMessages(tripId);
          final stopGina = gina.backend.watchMessages(tripId);
          final stopAlice = alice.backend.watchMessages(tripId);
          final stopJon = jon.backend.watchMessages(tripId);
          addTearDown(() {
            stopGina();
            stopAlice();
            stopJon();
          });
          await Future<void>.delayed(const Duration(seconds: 3));

          Future<void> waitFor(_App a, String body) async {
            for (var i = 0; i < 100; i++) {
              if (a.read(chatMessagesProvider).any((m) => m.body == body)) {
                return;
              }
              await Future<void>.delayed(const Duration(milliseconds: 100));
            }
            fail('${a.name} did not receive "$body" live');
          }

          await alice.backend.sendMessage(tripId, 'Welcome aboard!');
          await waitFor(gina, 'Welcome aboard!');
          await gina.backend.sendMessage(tripId, 'Thanks, Alice!');
          await waitFor(alice, 'Thanks, Alice!');
          await Future<void>.delayed(const Duration(seconds: 2));
          expect(
            jon.read(chatMessagesProvider),
            isEmpty,
            reason: 'Realtime must not deliver to non-members',
          );
          expect(
            await jon.db.from('trip_messages').select().eq('trip_id', tripId),
            isEmpty,
          );

          // Unread count and one grouped notification for Alice.
          await gina.backend.sendMessage(tripId, 'Shall we book the boat?');
          await alice.refresh();
          expect(alice.read(tripChatUnreadProvider(tripId)), 2);
          final chatNotes = alice
              .read(notificationsProvider)
              .where(
                (n) =>
                    n.tripId == tripId &&
                    n.type == NotificationType.message &&
                    !n.isRead,
              );
          expect(chatNotes, hasLength(1));
          await alice.backend.markChatRead(tripId);
          await alice.refresh();
          expect(alice.read(tripChatUnreadProvider(tripId)), 0);

          // 14. Messages persist: a fresh app for Gina loads the history.
          final saved = jsonEncode(gina.db.auth.currentSession!.toJson());
          final reopened = _App(gina.email, gina.name);
          SharedPreferences.setMockInitialValues({});
          await reopened.start(await SharedPreferences.getInstance());
          addTearDown(reopened.dispose);
          await reopened.db.auth.recoverSession(saved);
          reopened.c.invalidate(authProvider);
          reopened.read(authProvider);
          await reopened.refresh();
          await reopened.backend.loadMessages(tripId);
          expect(
            reopened.read(tripMessagesProvider(tripId)).map((m) => m.body),
            ['Welcome aboard!', 'Thanks, Alice!', 'Shall we book the boat?'],
          );

          // 16. One place left; Hari and Ivy ask; Alice approves both at once.
          await hari.backend.submitBooking(req(hari));
          await ivy.backend.submitBooking(req(ivy));
          await alice.refresh();
          final waiting = alice
              .read(tripBookingsProvider(tripId))
              .where((b) => b.status == BookingStatus.pending)
              .toList();
          expect(waiting, hasLength(2));
          final outcomes = await Future.wait([
            for (final b in waiting)
              alice.db
                  .rpc<dynamic>(
                    'review_booking',
                    params: {'p_booking_id': b.id, 'p_status': 'confirmed'},
                  )
                  .then((_) => 'ok', onError: (Object e) => 'refused'),
          ]);
          expect(outcomes.where((o) => o == 'ok'), hasLength(1));
          expect(outcomes.where((o) => o == 'refused'), hasLength(1));
          await alice.refresh();
          expect(alice.read(activeMembersProvider(tripId)), hasLength(3));
          final lost = alice
              .read(tripBookingsProvider(tripId))
              .firstWhere((b) => b.status == BookingStatus.pending);
          final loser = lost.userId == hari.db.auth.currentUser!.id
              ? hari
              : ivy;
          final winner = loser == hari ? ivy : hari;

          // 9/11. Alice rejects the other: not a member, no chat.
          await alice.backend.reviewBooking(lost, BookingStatus.rejected);
          await loser.refresh();
          expect(loser.read(myRoleProvider(tripId)), isNull);
          expect(
            await loser.db.from('trip_messages').select().eq('trip_id', tripId),
            isEmpty,
          );
          await expectLater(
            loser.backend.sendMessage(tripId, 'hello?'),
            throwsA(isA<BackendFailure>()),
          );

          // 15. Removal and leaving revoke access at once, live included.
          await winner.refresh();
          expect(
            await winner.db
                .from('trip_messages')
                .select()
                .eq('trip_id', tripId),
            hasLength(3),
          );
          await winner.backend.leaveTrip(tripId);
          expect(
            await winner.db
                .from('trip_messages')
                .select()
                .eq('trip_id', tripId),
            isEmpty,
          );
          await alice.refresh();
          final ginaMember = alice
              .read(activeMembersProvider(tripId))
              .firstWhere((m) => m.userId == gina.db.auth.currentUser!.id);
          await alice.backend.removeMember(ginaMember);
          await Future<void>.delayed(const Duration(seconds: 1));
          final before = gina.read(chatMessagesProvider).length;
          await alice.backend.sendMessage(tripId, 'After Gina left');
          await Future<void>.delayed(const Duration(seconds: 3));
          expect(
            gina.read(chatMessagesProvider),
            hasLength(before),
            reason: 'a removed member gets no more live messages',
          );
          expect(
            await gina.db.from('trip_messages').select().eq('trip_id', tripId),
            isEmpty,
          );
          await expectLater(
            gina.backend.sendMessage(tripId, 'still here?'),
            throwsA(isA<BackendFailure>()),
          );
        },
      );

      test(
        '19. each user gets their own login code at their own address',
        () async {
          const subject = 'Your TripMate sign-in code';
          final uma = _App('it-$run-uma@example.com', 'Uma Journey');
          final victor = _App('it-$run-victor@example.com', 'Victor Journey');
          for (final a in [uma, victor]) {
            SharedPreferences.setMockInitialValues({});
            await a.start(await SharedPreferences.getInstance());
            addTearDown(a.dispose);
            await register(a);
            await a.auth.signOut();
          }

          // Uma signs in through the app. At the same moment Victor's
          // client signs in with his password and asks for a code while
          // naming Uma's address (and copies) in the request body.
          await Future.wait([
            uma.auth.signIn(
              email: uma.email,
              password: _password,
              rememberMe: false,
            ),
            () async {
              await victor.db.auth.signInWithPassword(
                email: victor.email,
                password: _password,
              );
              final res = await victor.db.functions.invoke(
                'login-code',
                body: {
                  'email': uma.email,
                  'to': uma.email,
                  'cc': uma.email,
                  'bcc': 'attacker@example.com',
                },
              );
              final data = res.data as Map;
              expect(data['status'], 'sent');
              expect(data.containsKey('code'), isFalse);
            }(),
          ]);
          expect(uma.read(authProvider).isSignedIn, isFalse);

          final umaMails = await _waitForMail(uma.email, subject, 0);
          final victorMails = await _waitForMail(victor.email, subject, 0);
          // One code each, addressed only to the account's own address.
          expect(umaMails, hasLength(1));
          expect(victorMails, hasLength(1));
          expect(umaMails.single.to, [uma.email.toLowerCase()]);
          expect(victorMails.single.to, [victor.email.toLowerCase()]);
          expect(umaMails.single.code, isNot(victorMails.single.code));
          expect(await _mails('attacker@example.com', subject), isEmpty);

          // The sender is only the From address, never a recipient.
          for (final m in [umaMails.single, victorMails.single]) {
            final client = HttpClient();
            try {
              final msg = jsonDecode(
                await (await (await client.getUrl(
                  Uri.parse('$_mailpit/api/v1/message/${m.id}'),
                )).close()).transform(utf8.decoder).join(),
              ) as Map<String, dynamic>;
              final from = ((msg['From'] as Map)['Address'] as String)
                  .toLowerCase();
              expect(from, isNotEmpty);
              expect(m.to, isNot(contains(from)));
              expect(msg['Cc'] ?? const [], isEmpty);
              expect(msg['Bcc'] ?? const [], isEmpty);
            } finally {
              client.close();
            }
          }

          // A code works only for the account and session it was sent to.
          final wrong = await victor.db.rpc(
            'verify_login_code',
            params: {'p_code': umaMails.single.code},
          );
          expect((wrong as Map)['status'], 'invalid');
          await expectLater(
            victor.db.from('profiles').select(),
            throwsA(isA<PostgrestException>()),
          );
          final right = await victor.db.rpc(
            'verify_login_code',
            params: {'p_code': victorMails.single.code},
          );
          expect((right as Map)['status'], 'verified');
          expect(await victor.db.from('profiles').select('id'), isNotEmpty);

          await uma.auth.verifyLogin(umaMails.single.code);
          expect(uma.read(authProvider).isSignedIn, isTrue);

          // Without a user's access token there is no code at all.
          final client = HttpClient();
          try {
            for (final auth in [null, 'Bearer $_key', 'Bearer not-a-token']) {
              final req = await client.postUrl(
                Uri.parse('$_url/functions/v1/login-code'),
              );
              req.headers.set('apikey', _key);
              if (auth != null) req.headers.set('Authorization', auth);
              req.headers.contentType = ContentType.json;
              req.write(jsonEncode({'email': uma.email}));
              final res = await req.close();
              final body = await res.transform(utf8.decoder).join();
              expect(res.statusCode, 401, reason: '$auth: $body');
              expect(RegExp(r'\b\d{6}\b').hasMatch(body), isFalse);
            }
          } finally {
            client.close();
          }
          expect(await _mails(uma.email, subject), hasLength(1));
        },
      );
    },
  );
}
