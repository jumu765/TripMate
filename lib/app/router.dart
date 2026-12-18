import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:material_ui/material_ui.dart';

import '../features/admin/admin_console_screen.dart';
import '../features/auth/auth_controller.dart';
import '../features/auth/auth_return.dart';
import '../features/auth/guest_gate.dart';
import '../features/bookings/book_tour_screen.dart';
import '../features/bookings/my_bookings_screen.dart';
import '../features/bookings/trip_bookings_screen.dart';
import '../features/auth/forgot_password_screen.dart';
import '../features/auth/profile_setup_screen.dart';
import '../features/auth/reset_password_screen.dart';
import '../features/auth/sign_in_screen.dart';
import '../features/auth/sign_up_screen.dart';
import '../features/auth/verify_email_screen.dart';
import '../features/auth/verify_login_screen.dart';
import '../features/chat/trip_chat_view.dart';
import '../features/expenses/all_expenses_screen.dart';
import '../features/expenses/expense_details_screen.dart';
import '../features/expenses/expense_form_screen.dart';
import '../features/expenses/expenses_overview_screen.dart';
import '../features/explore/explore_screen.dart';
import '../features/explore/explore_trip_screen.dart';
import '../features/home/home_screen.dart';
import '../features/itinerary/activity_details_screen.dart';
import '../features/itinerary/activity_form_screen.dart';
import '../features/members/invite_member_screen.dart';
import '../features/members/join_requests_screen.dart';
import '../features/members/member_details_screen.dart';
import '../features/notifications/notification_details_screen.dart';
import '../features/notifications/notifications_screen.dart';
import '../features/onboarding/onboarding_screen.dart';
import '../features/onboarding/splash_screen.dart';
import '../features/profile/about_screen.dart';
import '../features/profile/edit_profile_screen.dart';
import '../features/profile/help_screen.dart';
import '../features/profile/legal_screen.dart';
import '../features/profile/notification_prefs_screen.dart';
import '../features/profile/profile_screen.dart';
import '../features/profile/settings_screen.dart';
import '../features/reports/analytics_screen.dart';
import '../features/settlements/balances_screen.dart';
import '../features/settlements/record_settlement_screen.dart';
import '../features/settlements/settlement_details_screen.dart';
import '../features/trips/invitations_screen.dart';
import '../features/trips/my_trips_screen.dart';
import '../features/trips/trip_form_screen.dart';
import '../features/destinations/destination_details_screen.dart';
import '../features/trips/trip_audience_screen.dart';
import '../features/trips/trip_permissions_screen.dart';
import '../features/explore_bd/explore_bd_routes.dart';
import '../features/trips/trip_workspace_screen.dart';
import '../data/models/trip.dart';
import 'main_shell.dart';
import 'not_found_screen.dart';
import 'routes.dart';

final _rootKey = GlobalKey<NavigatorState>(debugLabel: 'root');

final routerProvider = Provider<GoRouter>((ref) {
  final router = GoRouter(
    navigatorKey: _rootKey,
    initialLocation: AppRoutes.splash,
    debugLogDiagnostics: false,
    // Auth guard. Guests (signed out) may browse Home, Explore, public tour
    // details and Explore Bangladesh. Anything that needs an account sends
    // them to sign in, remembering the page so they come back to it.
    redirect: (context, state) {
      final auth = ref.read(authProvider);
      final signedIn = auth.isSignedIn;
      final path = state.matchedLocation;
      if (!signedIn && !AppRoutes.isGuestPath(path)) {
        ref
            .read(authReturnProvider)
            .remember(state.uri.toString(), AppRoutes.signInReasonFor(path));
        // A sign-up or sign-in waiting for its email code goes back to the
        // code screen; anyone else signs in. Accounts and sessions that have
        // not passed the email step never reach the app.
        if (auth.pendingEmail != null) return AppRoutes.verifyEmail;
        if (auth.loginEmail != null) return AppRoutes.verifyLogin;
        return AppRoutes.signIn;
      }
      if (signedIn && AppRoutes.signedOutOnly.contains(path)) {
        return ref.read(authReturnProvider).take() ?? AppRoutes.home;
      }
      return null;
    },
    errorBuilder: (context, state) =>
        NotFoundScreen(location: state.uri.toString()),
    routes: [
      // ---------------- Onboarding & auth ----------------
      GoRoute(path: AppRoutes.splash, builder: (_, _) => const SplashScreen()),
      GoRoute(
        path: AppRoutes.onboarding,
        builder: (_, _) => const OnboardingScreen(),
      ),
      GoRoute(path: AppRoutes.signIn, builder: (_, _) => const SignInScreen()),
      GoRoute(
        path: AppRoutes.signUp,
        builder: (_, state) {
          final prefill = state.extra is Map ? state.extra! as Map : const {};
          return SignUpScreen(
            initialName: prefill['name'] as String?,
            initialEmail: prefill['email'] as String?,
          );
        },
      ),
      GoRoute(
        path: AppRoutes.forgotPassword,
        builder: (_, _) => const ForgotPasswordScreen(),
      ),
      GoRoute(
        path: AppRoutes.resetPassword,
        builder: (_, _) => const ResetPasswordScreen(),
      ),
      GoRoute(
        path: AppRoutes.verifyEmail,
        builder: (_, _) => const VerifyEmailScreen(),
      ),
      GoRoute(
        path: AppRoutes.verifyLogin,
        builder: (_, _) => const VerifyLoginScreen(),
      ),
      GoRoute(
        path: AppRoutes.profileSetup,
        builder: (_, _) => const ProfileSetupScreen(),
      ),

      // ---------------- Main app with bottom navigation ----------------
      StatefulShellRoute.indexedStack(
        builder: (context, state, shell) => MainShell(navigationShell: shell),
        branches: [
          StatefulShellBranch(
            routes: [
              GoRoute(
                path: AppRoutes.home,
                builder: (_, _) => const HomeScreen(),
              ),
            ],
          ),
          StatefulShellBranch(
            routes: [
              GoRoute(
                path: AppRoutes.explore,
                builder: (_, _) => const ExploreScreen(),
              ),
            ],
          ),
          StatefulShellBranch(
            routes: [
              GoRoute(
                path: AppRoutes.trips,
                builder: (_, _) => const GuestGate(
                  icon: LucideIcons.map,
                  title: 'Your trips live here',
                  message:
                      'Log in or create a free account to plan trips, invite '
                      'friends and keep your itinerary in one place.',
                  child: MyTripsScreen(),
                ),
              ),
            ],
          ),
          StatefulShellBranch(
            routes: [
              GoRoute(
                path: AppRoutes.expenses,
                builder: (_, _) => const GuestGate(
                  icon: LucideIcons.wallet,
                  title: 'Split costs with your group',
                  message:
                      'Log in to record shared expenses and see who owes whom.',
                  child: ExpensesOverviewScreen(),
                ),
              ),
            ],
          ),
          StatefulShellBranch(
            routes: [
              GoRoute(
                path: AppRoutes.profile,
                builder: (_, _) => const GuestGate(
                  icon: LucideIcons.circleUserRound,
                  title: 'Welcome to TripMate',
                  message:
                      'You are browsing as a guest. Log in or sign up to book '
                      'tours, save favourites and manage your trips.',
                  showInfoLinks: true,
                  child: ProfileScreen(),
                ),
              ),
            ],
          ),
        ],
      ),

      // ---------------- Explore ----------------
      GoRoute(
        path: '/explore/trip/:tripId',
        builder: (_, s) =>
            ExploreTripScreen(tripId: s.pathParameters['tripId']!),
        routes: [
          GoRoute(
            path: 'book',
            builder: (_, s) =>
                BookTourScreen(tripId: s.pathParameters['tripId']!),
          ),
        ],
      ),
      GoRoute(
        path: AppRoutes.myBookings,
        builder: (_, _) => const MyBookingsScreen(),
      ),

      // ---------------- Trips ----------------
      GoRoute(
        path: AppRoutes.createTrip,
        builder: (_, s) {
          final q = s.uri.queryParameters;
          return TripFormScreen(
            initialDestination: q['destination'],
            initialCategory: TripCategory.values
                .where((c) => c.name == q['category'])
                .firstOrNull,
            initialBudgetCents: int.tryParse(q['budget'] ?? ''),
          );
        },
      ),
      // Explore Bangladesh: an independent destination guide module.
      ...exploreBdRoutes,
      GoRoute(
        path: '/destination/:id',
        builder: (_, s) =>
            DestinationDetailsScreen(destinationId: s.pathParameters['id']!),
      ),
      GoRoute(
        path: AppRoutes.invitations,
        builder: (_, _) => const InvitationsScreen(),
      ),
      GoRoute(
        path: '/trip/:tripId',
        builder: (_, s) => TripWorkspaceScreen(
          tripId: s.pathParameters['tripId']!,
          initialTab: s.uri.queryParameters['tab'],
        ),
        routes: [
          GoRoute(
            path: 'edit',
            builder: (_, s) =>
                TripFormScreen(tripId: s.pathParameters['tripId']),
          ),
          GoRoute(
            path: 'bookings',
            builder: (_, s) =>
                TripBookingsScreen(tripId: s.pathParameters['tripId']!),
          ),
          GoRoute(
            path: 'chat',
            builder: (_, s) =>
                TripChatScreen(tripId: s.pathParameters['tripId']!),
          ),
          GoRoute(
            path: 'audience',
            builder: (_, s) =>
                TripAudienceScreen(tripId: s.pathParameters['tripId']!),
          ),
          GoRoute(
            path: 'permissions',
            builder: (_, s) =>
                TripPermissionsScreen(tripId: s.pathParameters['tripId']!),
          ),
          GoRoute(
            path: 'report',
            builder: (_, s) =>
                AnalyticsScreen(tripId: s.pathParameters['tripId']),
          ),
          GoRoute(
            path: 'itinerary/new',
            builder: (_, s) => ActivityFormScreen(
              tripId: s.pathParameters['tripId']!,
              initialDate: DateTime.tryParse(
                s.uri.queryParameters['date'] ?? '',
              ),
            ),
          ),
          GoRoute(
            path: 'itinerary/:itemId',
            builder: (_, s) => ActivityDetailsScreen(
              tripId: s.pathParameters['tripId']!,
              itemId: s.pathParameters['itemId']!,
            ),
          ),
          GoRoute(
            path: 'itinerary/:itemId/edit',
            builder: (_, s) => ActivityFormScreen(
              tripId: s.pathParameters['tripId']!,
              itemId: s.pathParameters['itemId'],
            ),
          ),
          GoRoute(
            path: 'members/invite',
            builder: (_, s) =>
                InviteMemberScreen(tripId: s.pathParameters['tripId']!),
          ),
          GoRoute(
            path: 'members/requests',
            builder: (_, s) =>
                JoinRequestsScreen(tripId: s.pathParameters['tripId']!),
          ),
          GoRoute(
            path: 'members/:memberId',
            builder: (_, s) => MemberDetailsScreen(
              tripId: s.pathParameters['tripId']!,
              memberId: s.pathParameters['memberId']!,
            ),
          ),
          GoRoute(
            path: 'settlements/new',
            builder: (_, s) => RecordSettlementScreen(
              tripId: s.pathParameters['tripId']!,
              fromUserId: s.uri.queryParameters['from'],
              toUserId: s.uri.queryParameters['to'],
              amountCents: int.tryParse(s.uri.queryParameters['amount'] ?? ''),
            ),
          ),
        ],
      ),

      // ---------------- Expenses & settlements ----------------
      GoRoute(
        path: AppRoutes.allExpenses,
        builder: (_, s) =>
            AllExpensesScreen(tripId: s.uri.queryParameters['tripId']),
      ),
      GoRoute(
        path: AppRoutes.analytics,
        builder: (_, s) =>
            AnalyticsScreen(tripId: s.uri.queryParameters['tripId']),
      ),
      GoRoute(
        path: AppRoutes.balances,
        builder: (_, _) => const BalancesScreen(),
      ),
      GoRoute(
        path: AppRoutes.addExpense,
        builder: (_, s) =>
            ExpenseFormScreen(tripId: s.uri.queryParameters['tripId']),
      ),
      GoRoute(
        path: '/expense/:expenseId',
        builder: (_, s) =>
            ExpenseDetailsScreen(expenseId: s.pathParameters['expenseId']!),
        routes: [
          GoRoute(
            path: 'edit',
            builder: (_, s) =>
                ExpenseFormScreen(expenseId: s.pathParameters['expenseId']),
          ),
        ],
      ),
      GoRoute(
        path: '/settlement/:settlementId',
        builder: (_, s) => SettlementDetailsScreen(
          settlementId: s.pathParameters['settlementId']!,
        ),
      ),

      // ---------------- Notifications ----------------
      GoRoute(
        path: AppRoutes.notifications,
        builder: (_, _) => const NotificationsScreen(),
        routes: [
          GoRoute(
            path: ':id',
            builder: (_, s) =>
                NotificationDetailsScreen(id: s.pathParameters['id']!),
          ),
        ],
      ),

      // ---------------- Profile & settings ----------------
      GoRoute(
        path: AppRoutes.editProfile,
        builder: (_, _) => const EditProfileScreen(),
      ),
      GoRoute(
        path: AppRoutes.settings,
        builder: (_, _) => const SettingsScreen(),
      ),
      GoRoute(
        path: AppRoutes.notificationPrefs,
        builder: (_, _) => const NotificationPrefsScreen(),
      ),
      GoRoute(path: AppRoutes.help, builder: (_, _) => const HelpScreen()),
      GoRoute(path: AppRoutes.about, builder: (_, _) => const AboutScreen()),
      GoRoute(
        path: AppRoutes.privacy,
        builder: (_, _) => const LegalScreen(doc: LegalDoc.privacy),
      ),
      GoRoute(
        path: AppRoutes.terms,
        builder: (_, _) => const LegalScreen(doc: LegalDoc.terms),
      ),

      // ---------------- Administration ----------------
      GoRoute(
        path: AppRoutes.admin,
        builder: (_, _) => const AdminConsoleScreen(),
      ),
    ],
  );
  // When the session ends (sign-out elsewhere, expired refresh token), send
  // the user back to sign-in from wherever they are.
  ref.listen(authProvider.select((a) => a.isSignedIn), (was, now) {
    if (was == true && !now) router.refresh();
  });
  ref.onDispose(router.dispose);
  return router;
});
