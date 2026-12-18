import 'package:go_router/go_router.dart';

import 'screens/explore_attraction_screen.dart';
import 'screens/explore_bd_screen.dart';
import 'screens/explore_budget_screen.dart';
import 'screens/explore_destination_screen.dart';

/// Paths of the Explore Bangladesh module (separate from `/explore`, which
/// lists public trips, and `/destination`, the Featured Destinations banner).
abstract final class ExploreBdRoutes {
  static const root = '/explore-bangladesh';

  static String gallery({
    String? category,
    String? division,
    bool saved = false,
  }) => Uri(
    path: root,
    queryParameters: {
      'category': ?category,
      'division': ?division,
      if (saved) 'saved': '1',
    },
  ).toString();

  static String destination(String id) => '$root/$id';
  static String attraction(String id, String attractionId) =>
      '$root/$id/attraction/$attractionId';
  static String budget(String id) => '$root/$id/budget';
}

/// Top-level routes, added to the app router.
final exploreBdRoutes = <RouteBase>[
  GoRoute(
    path: ExploreBdRoutes.root,
    builder: (_, s) {
      final q = s.uri.queryParameters;
      return ExploreBangladeshScreen(
        initialCategory: q['category'],
        initialDivision: q['division'],
        initialSavedOnly: q['saved'] == '1',
      );
    },
    routes: [
      GoRoute(
        path: ':id',
        builder: (_, s) =>
            ExploreDestinationScreen(destinationId: s.pathParameters['id']!),
        routes: [
          GoRoute(
            path: 'attraction/:attractionId',
            builder: (_, s) => ExploreAttractionScreen(
              destinationId: s.pathParameters['id']!,
              attractionId: s.pathParameters['attractionId']!,
            ),
          ),
          GoRoute(
            path: 'budget',
            builder: (_, s) =>
                ExploreBudgetScreen(destinationId: s.pathParameters['id']!),
          ),
        ],
      ),
    ],
  ),
];
