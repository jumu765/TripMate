// Booking, visibility and bilingual-content journeys in demo mode.
//
// The demo user is u1 (Ayaan): owner of t1 (Private) and t3 (Custom, with a
// pending booking from u4), and selected to see t11 (Custom, owned by u5).
// t9 is a Public tour u1 has no part in.

import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:tripmate/app/routes.dart';
import 'package:tripmate/core/theme/app_theme.dart';
import 'package:tripmate/data/models/booking.dart';
import 'package:tripmate/data/repositories/repositories.dart';
import 'package:tripmate/data/repositories/selectors.dart';
import 'package:tripmate/features/explore_bd/data/explore_models.dart';
import 'package:tripmate/features/explore_bd/data/explore_providers.dart';
import 'package:tripmate/features/explore_bd/explore_bd_routes.dart';
import 'package:tripmate/features/explore_bd/widgets/explore_language.dart';

import 'interactions_test.dart' show Harness, start, finish;

Finder key(String k) => find.byKey(Key(k));

final _bangla = RegExp('[\u0980-\u09FF]');
final _latin = RegExp('[A-Za-z]');

/// Share of letters in [text] that are Bangla script (0 to 1).
double banglaShare(String text) {
  final b = _bangla.allMatches(text).length;
  final l = _latin.allMatches(text).length;
  return b + l == 0 ? 0 : b / (b + l);
}

/// Scrolls [f] to the middle of the screen (clear of pinned bars) and taps
/// it, failing if the tap would miss.
Future<void> tapMid(Harness h, Finder f) async {
  await h.reveal(f);
  await Scrollable.ensureVisible(h.tester.element(f.first), alignment: 0.5);
  await h.tester.pump();
  await h.tester.tap(f.first);
  await h.tester.pump();
}

/// Every Text inside [f], joined.
String textIn(WidgetTester tester, Finder f) => [
  for (final t in tester.widgetList<Text>(
    find.descendant(of: f, matching: find.byType(Text)),
  ))
    t.data ?? t.textSpan?.toPlainText() ?? '',
].join('\n');

void main() {
  group('Book tour', () {
    testWidgets('a Public tour shows its badge and the Book tour action', (
      tester,
    ) async {
      final h = await start(tester);
      await h.push(AppRoutes.exploreTrip('t9'));
      expect(key('visibility-public'), findsWidgets);
      expect(key('book-tour-button'), findsOneWidget);
      expect(key('request-join-button'), findsOneWidget);
      await finish(h);
    });

    testWidgets('validates, then sends once and confirms', (tester) async {
      final h = await start(tester);
      await h.push(AppRoutes.exploreTrip('t9'));
      await h.tap(key('book-tour-button'));
      await h.settle(800);

      // Email is prefilled from the profile.
      expect(
        h.tester
            .widget<TextField>(
              find.descendant(
                of: key('booking-email'),
                matching: find.byType(TextField),
              ),
            )
            .controller!
            .text,
        'ayaan.rahman@example.com',
      );

      // Empty phone and no date: field errors, nothing sent.
      await h.tester.enterText(
        find.descendant(
          of: key('booking-phone'),
          matching: find.byType(TextField),
        ),
        '',
      );
      await h.tap(key('booking-submit'));
      await h.settle(600);
      expect(find.text('Enter a contact phone number'), findsOneWidget);
      expect(find.text('Choose a date'), findsWidgets);

      // An invalid number is explained.
      await h.tester.enterText(
        find.descendant(
          of: key('booking-phone'),
          matching: find.byType(TextField),
        ),
        '12345',
      );
      await h.tester.pump();
      expect(
        find.text('Enter a valid number, e.g. 01712345678 or +8801712345678'),
        findsOneWidget,
      );
      await h.tester.enterText(
        find.descendant(
          of: key('booking-phone'),
          matching: find.byType(TextField),
        ),
        '01712345678',
      );
      await h.tap(key('booking-people-plus'));

      // Pick the first allowed date.
      await h.tap(key('booking-date'));
      await h.settle(600);
      await h.tapText('OK');
      await h.settle(600);

      await h.tester.enterText(
        find.descendant(
          of: key('booking-message'),
          matching: find.byType(TextField),
        ),
        'Vegetarian food for two, please.',
      );

      // Two quick taps: only one booking may be created.
      await h.reveal(key('booking-submit'));
      await h.tester.tap(key('booking-submit'));
      await h.tester.pump();
      await h.tester.tap(key('booking-submit'), warnIfMissed: false);
      await h.settle();

      expect(key('booking-confirmation'), findsOneWidget);
      expect(find.text('Booking request sent'), findsOneWidget);
      final saved = h
          .read(bookingsProvider)
          .where((b) => b.tripId == 't9' && b.userId == 'u1')
          .toList();
      expect(saved, hasLength(1));
      expect(saved.single.phone, '+8801712345678');
      expect(saved.single.participants, 2);
      expect(saved.single.message, 'Vegetarian food for two, please.');
      expect(saved.single.status, BookingStatus.pending);

      // Back on the tour, the bar shows the booking instead of the form.
      await h.tap(key('booking-view-mine'));
      await h.settle();
      expect(key('my-bookings-list'), findsOneWidget);
      expect(key('booking-${saved.single.id}'), findsOneWidget);
      await finish(h);
    });

    testWidgets('the traveller sees and cancels their bookings', (
      tester,
    ) async {
      final h = await start(tester);
      await h.push(AppRoutes.myBookings);
      expect(key('booking-b2'), findsOneWidget);
      expect(key('booking-status-confirmed'), findsWidgets);
      // The traveller's own card never shows the call/email actions.
      expect(key('booking-phone-b2'), findsNothing);
      await h.expectShown('See you at Lalbagh Fort gate at 8 am.');

      await h.tap(key('booking-cancel-b2'));
      await h.settle(600);
      await h.tap(
        find.descendant(
          of: find.byType(AlertDialog),
          matching: find.text('Cancel booking'),
        ),
      );
      await h.settle();
      expect(
        h.read(bookingsProvider).firstWhere((b) => b.id == 'b2').status,
        BookingStatus.cancelled,
      );
      await finish(h);
    });
  });

  group('Creator manages bookings', () {
    testWidgets('sees contact details and confirms with a note', (
      tester,
    ) async {
      final h = await start(tester);
      await h.push(AppRoutes.tripBookings('t3'));
      expect(key('trip-bookings-list'), findsOneWidget);
      expect(find.text('Farhan Ahmed'), findsOneWidget);
      expect(key('booking-phone-b1'), findsOneWidget);
      expect(find.text('+8801700000004'), findsOneWidget);
      expect(find.text('farhan.ahmed@example.com'), findsOneWidget);

      await h.tap(key('booking-confirm-b1'));
      await h.settle(600);
      await h.tester.enterText(key('booking-note'), 'Meet at Mongla jetty.');
      await h.tap(key('booking-note-submit'));
      await h.settle();

      final b1 = h.read(bookingsProvider).firstWhere((b) => b.id == 'b1');
      expect(b1.status, BookingStatus.confirmed);
      expect(b1.responseNote, 'Meet at Mongla jetty.');
      expect(key('booking-org-cancel-b1'), findsOneWidget);
      await finish(h);
    });

    testWidgets('the trip overview links to bookings and audience', (
      tester,
    ) async {
      final h = await start(tester);
      await h.go(AppRoutes.trip('t3'));
      await h.reveal(key('tour-access-card'));
      expect(key('tour-bookings-link'), findsOneWidget);
      // The workspace's NestedScrollView makes scroll-then-tap unreliable
      // in tests; trigger the link's own action.
      await h.reveal(key('tour-audience-link'));
      tester.widget<ListTile>(key('tour-audience-link')).onTap!();
      await h.settle();
      expect(key('audience-chip-farhan.ahmed@example.com'), findsOneWidget);
      await finish(h);
    });

    testWidgets('non-managers cannot open a tour’s bookings', (tester) async {
      final h = await start(tester);
      // u1 is not a member of t9.
      await h.push(AppRoutes.tripBookings('t9'));
      expect(find.text('Bookings unavailable'), findsOneWidget);
      expect(key('trip-bookings-list'), findsNothing);
      await finish(h);
    });
  });

  group('Visibility', () {
    testWidgets('the trip form offers Public, Private and Custom', (
      tester,
    ) async {
      final h = await start(tester);
      await h.push(AppRoutes.createTrip);
      for (final v in ['public', 'private', 'custom']) {
        await h.reveal(key('visibility-option-$v'));
        expect(key('visibility-option-$v'), findsOneWidget);
      }
      expect(key('audience-editor'), findsNothing);
      await h.tap(key('visibility-option-custom'));
      await h.settle(400);
      await h.reveal(key('audience-editor'));
      expect(key('audience-editor'), findsOneWidget);
      await finish(h);
    });

    testWidgets('a Custom tour shared with the user is listed and opens', (
      tester,
    ) async {
      final h = await start(tester);
      await h.go(AppRoutes.explore);
      await h.reveal(key('explore-shared-with-you'));
      await h.expectShown('Tanguar Haor Houseboat');
      await h.push(AppRoutes.exploreTrip('t11'));
      expect(key('visibility-custom'), findsWidgets);
      // Custom tours can be booked by the people they are shared with, but
      // only Public tours take join requests.
      expect(key('book-tour-button'), findsOneWidget);
      expect(key('request-join-button'), findsNothing);
      await finish(h);
    });

    testWidgets('a direct link to a tour the user may not see is not found', (
      tester,
    ) async {
      final h = await start(tester);
      // Take u1 out of t11's audience: the link must stop working.
      h.read(audienceProvider.notifier).remove('a2');
      expect(h.read(canViewTripProvider('t11')), isFalse);
      await h.push(AppRoutes.exploreTrip('t11'));
      expect(find.text('Trip not found'), findsOneWidget);
      await h.push(AppRoutes.bookTour('t11'));
      expect(find.text('Tour not found'), findsOneWidget);
      await finish(h);
    });
  });

  group('Explore Bangladesh language', () {
    testWidgets('বাংলা shows Bangla and English shows English', (tester) async {
      final h = await start(tester);
      await h.push(ExploreBdRoutes.destination('coxs-bazar'));
      expect(key('explore-language-selector'), findsOneWidget);
      expect(
        tester.widget<Text>(key('explore-destination-name')).data,
        "Cox's Bazar",
      );

      await tapMid(h, key('explore-lang-bn'));
      await h.settle(600);
      expect(
        tester.widget<Text>(key('explore-destination-name')).data,
        'কক্সবাজার',
      );
      expect(key('explore-translation-note'), findsOneWidget);
      for (final section in ['introduction', 'famous', 'transport', 'safety']) {
        await h.reveal(key('explore-section-$section'));
        final text = textIn(tester, key('explore-section-$section'));
        // Bangla throughout (a few Latin letters, e.g. "km", are fine).
        expect(banglaShare(text), greaterThan(0.9), reason: section);
      }
      expect(key('explore-translation-unavailable'), findsNothing);
      // The choice is remembered.
      expect(h.read(exploreLanguageProvider), ExploreLang.bn);

      await tapMid(h, key('explore-lang-en'));
      await h.settle(600);
      for (final section in ['introduction', 'famous', 'transport', 'safety']) {
        await h.reveal(key('explore-section-$section'));
        final text = textIn(tester, key('explore-section-$section'));
        // English throughout. Source text may quote a Bengali name, e.g.
        // "Cox's Bazar Beach (Bengali: কক্সবাজার সমুদ্র সৈকত)".
        expect(banglaShare(text), lessThan(0.1), reason: section);
      }
      await h.reveal(key('explore-destination-name'));
      expect(
        tester.widget<Text>(key('explore-destination-name')).data,
        "Cox's Bazar",
      );
      await finish(h);
    });

    testWidgets('missing Bangla text says so instead of showing English', (
      tester,
    ) async {
      await tester.pumpWidget(
        MaterialApp(
          theme: AppTheme.light(useGoogleFonts: false),
          home: const Scaffold(
            body: Column(
              children: [
                ExploreLocalizedText(null, lang: ExploreLang.bn),
                ExploreLocalizedText('সুন্দরবন', lang: ExploreLang.bn),
              ],
            ),
          ),
        ),
      );
      expect(key('explore-translation-unavailable'), findsOneWidget);
      expect(find.text('সুন্দরবন'), findsOneWidget);
      // The fallback picks the requested language only.
      expect(exploreText(ExploreLang.bn, 'Sundarbans', null), isNull);
      expect(exploreText(ExploreLang.bn, 'Sundarbans', 'সুন্দরবন'), 'সুন্দরবন');
      expect(
        exploreText(ExploreLang.en, 'Sundarbans', 'সুন্দরবন'),
        'Sundarbans',
      );
    });
  });
}
