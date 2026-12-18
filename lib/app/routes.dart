import '../data/models/trip.dart';

/// Central list of every route path in TripMate.
///
/// Use the helper functions to build paths with parameters, e.g.
/// `context.push(AppRoutes.trip('t1', tab: 'expenses'))`.
/// See `docs/ROUTES.md` for a description of every screen.
abstract final class AppRoutes {
  // Onboarding & authentication (no bottom navigation)
  static const splash = '/splash';
  static const onboarding = '/onboarding';
  static const signIn = '/sign-in';
  static const signUp = '/sign-up';
  static const forgotPassword = '/forgot-password';
  static const resetPassword = '/reset-password';
  static const verifyEmail = '/verify-email';

  /// Step 2 of signing in: the login email code.
  static const verifyLogin = '/verify-login';
  static const profileSetup = '/profile-setup';

  // Bottom navigation tabs
  static const home = '/home';
  static const explore = '/explore';
  static const trips = '/trips';
  static const expenses = '/expenses';
  static const profile = '/profile';

  // Full-screen pages
  static const createTrip = '/trips/new';
  static const invitations = '/invitations';
  static const allExpenses = '/expenses/all';
  static const analytics = '/expenses/analytics';
  static const balances = '/expenses/balances';
  static const addExpense = '/expenses/new';
  static const notifications = '/notifications';
  static const editProfile = '/profile/edit';
  static const settings = '/settings';
  static const notificationPrefs = '/settings/notifications';
  static const help = '/help';
  static const about = '/about';
  static const privacy = '/legal/privacy';
  static const terms = '/legal/terms';
  static const admin = '/admin';

  /// Paths reachable without signing in.
  static const publicPaths = {
    splash,
    onboarding,
    signIn,
    signUp,
    forgotPassword,
    resetPassword,
    verifyEmail,
    verifyLogin,
  };

  /// Paths a signed-in user is sent away from (to Home).
  static const signedOutOnly = {onboarding, signIn, signUp, verifyLogin};

  /// Tabs and pages guests (signed-out visitors) may open. The My Trips,
  /// Expenses and Profile tabs open too, but show a sign-in prompt.
  static const _guestPages = {
    home,
    explore,
    trips,
    expenses,
    profile,
    help,
    about,
    privacy,
    terms,
  };

  static final _guestPatterns = [
    // A tour's public details (its booking form needs an account).
    RegExp(r'^/explore/trip/[^/]+$'),
    // Explore Bangladesh: gallery, destinations, attractions, budget.
    RegExp(r'^/explore-bangladesh(/.*)?$'),
    // Featured Destinations banner pages.
    RegExp(r'^/destination/[^/]+$'),
  ];

  /// Whether a signed-out visitor may open [path] (no query string).
  static bool isGuestPath(String path) =>
      publicPaths.contains(path) ||
      _guestPages.contains(path) ||
      _guestPatterns.any((p) => p.hasMatch(path));

  /// Why signing in is needed to open [path], shown on the sign-in screen.
  static String signInReasonFor(String path) {
    if (RegExp(r'^/explore/trip/[^/]+/book$').hasMatch(path)) {
      return 'Please log in or create an account to book this tour.';
    }
    if (path == createTrip || path.startsWith('/trips/new')) {
      return 'Please log in or create an account to create a trip.';
    }
    return 'Please log in or create an account to continue.';
  }

  static String exploreTrip(String tripId) => '/explore/trip/$tripId';

  /// Booking form for a tour.
  static String bookTour(String tripId) => '/explore/trip/$tripId/book';

  /// The signed-in user's booking history.
  static const myBookings = '/bookings';

  /// A trip's private group chat (active members only).
  static String tripChat(String tripId) => '/trip/$tripId/chat';

  /// Booking requests for a tour (owner/admins).
  static String tripBookings(String tripId) => '/trip/$tripId/bookings';

  /// People who can see a Custom tour (owner/admins).
  static String tripAudience(String tripId) => '/trip/$tripId/audience';

  /// A featured destination's guide page.
  static String destination(String id) => '/destination/$id';

  /// The new-trip form with the destination and type (and optionally the
  /// budget, in poisha) filled in.
  static String createTripFor({
    required String destination,
    TripCategory? category,
    int? budgetCents,
  }) => Uri(
    path: createTrip,
    queryParameters: {
      'destination': destination,
      'category': ?category?.name,
      if (budgetCents != null && budgetCents > 0) 'budget': '$budgetCents',
    },
  ).toString();

  /// Trip workspace. [tab] is one of: overview, itinerary, members,
  /// expenses, settlements, settings.
  static String trip(String tripId, {String? tab}) =>
      tab == null ? '/trip/$tripId' : '/trip/$tripId?tab=$tab';
  static String editTrip(String tripId) => '/trip/$tripId/edit';
  static String tripPermissions(String tripId) => '/trip/$tripId/permissions';
  static String tripReport(String tripId) => '/trip/$tripId/report';
  static String tripExpenses(String tripId) => '/expenses/all?tripId=$tripId';

  static String addActivity(String tripId, {DateTime? date}) => date == null
      ? '/trip/$tripId/itinerary/new'
      : '/trip/$tripId/itinerary/new?date=${date.toIso8601String()}';
  static String activity(String tripId, String itemId) =>
      '/trip/$tripId/itinerary/$itemId';
  static String editActivity(String tripId, String itemId) =>
      '/trip/$tripId/itinerary/$itemId/edit';

  static String inviteMember(String tripId) => '/trip/$tripId/members/invite';
  static String joinRequests(String tripId) => '/trip/$tripId/members/requests';
  static String member(String tripId, String memberId) =>
      '/trip/$tripId/members/$memberId';

  static String addExpenseFor(String tripId) => '/expenses/new?tripId=$tripId';
  static String expense(String expenseId) => '/expense/$expenseId';
  static String editExpense(String expenseId) => '/expense/$expenseId/edit';

  static String recordSettlement(
    String tripId, {
    String? from,
    String? to,
    int? amountCents,
  }) {
    final q = <String>[
      if (from != null) 'from=$from',
      if (to != null) 'to=$to',
      if (amountCents != null) 'amount=$amountCents',
    ];
    return '/trip/$tripId/settlements/new${q.isEmpty ? '' : '?${q.join('&')}'}';
  }

  static String settlement(String settlementId) => '/settlement/$settlementId';
  static String notification(String id) => '/notifications/$id';
}
