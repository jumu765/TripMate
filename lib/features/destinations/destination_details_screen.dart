import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:material_ui/material_ui.dart';

import '../../app/not_found_screen.dart';
import '../../app/routes.dart';
import '../../core/theme/app_colors.dart';
import '../../core/theme/app_theme.dart';
import '../../core/widgets/common.dart';
import '../../data/featured_destinations.dart';
import '../../data/models/destination.dart';
import '../../data/models/trip.dart';
import '../../data/repositories/selectors.dart';
import '../trips/widgets/trip_card.dart';
import 'widgets/destination_image.dart';

/// Real trips to [destination]: the user's own and public ones they can
/// join. Empty when TripMate has none; nothing is invented.
final destinationTripsProvider =
    Provider.family<({List<Trip> mine, List<Trip> public}), String>((ref, id) {
      final d = featuredDestinationById(id);
      if (d == null) return (mine: const [], public: const []);
      final mine = ref
          .watch(myTripsProvider)
          .where((t) => !t.isArchived && d.matchesTrip(t))
          .toList();
      final public = ref
          .watch(exploreTripsProvider)
          .where(d.matchesTrip)
          .toList();
      return (mine: mine, public: public);
    });

class DestinationDetailsScreen extends ConsumerWidget {
  const DestinationDetailsScreen({super.key, required this.destinationId});

  final String destinationId;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final d = featuredDestinationById(destinationId);
    if (d == null) {
      return const NotFoundScreen(title: 'Destination not found');
    }
    final trips = ref.watch(destinationTripsProvider(d.id));

    return Scaffold(
      body: CustomScrollView(
        slivers: [
          SliverAppBar(
            pinned: true,
            stretch: true,
            expandedHeight: 300,
            foregroundColor: Colors.white,
            backgroundColor: d.placeholderColor,
            title: Text(d.name),
            flexibleSpace: FlexibleSpaceBar(
              collapseMode: CollapseMode.parallax,
              background: Stack(
                fit: StackFit.expand,
                children: [
                  Hero(
                    tag: 'destination-${d.id}',
                    child: DestinationImage(destination: d),
                  ),
                  const DecoratedBox(
                    decoration: BoxDecoration(
                      gradient: LinearGradient(
                        begin: Alignment.topCenter,
                        end: Alignment.bottomCenter,
                        colors: [
                          Color(0x66000000),
                          Color(0x00000000),
                          Color(0x99000000),
                        ],
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ),
          SliverToBoxAdapter(
            child: Padding(
              padding: const EdgeInsets.fromLTRB(20, 20, 20, 0),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: [
                      Icon(
                        LucideIcons.mapPin,
                        size: 16,
                        color: context.colors.primary,
                      ),
                      const SizedBox(width: 6),
                      Expanded(
                        child: Text(
                          d.location,
                          style: context.text.labelLarge?.copyWith(
                            color: context.colors.primary,
                          ),
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 6),
                  Text(d.name, style: context.text.headlineMedium),
                  const SizedBox(height: 4),
                  Text(
                    d.tagline,
                    style: context.text.titleSmall?.copyWith(
                      color: context.palette.muted,
                    ),
                  ),
                  const SizedBox(height: 14),
                  const _GuideNote(),
                  const SizedBox(height: 16),
                  Text(d.description, style: context.text.bodyLarge),
                  const SizedBox(height: 18),
                  Text('Highlights', style: context.text.titleMedium),
                  const SizedBox(height: 10),
                  Wrap(
                    spacing: 8,
                    runSpacing: 8,
                    children: [
                      for (final h in d.highlights)
                        Chip(
                          avatar: Icon(
                            LucideIcons.sparkles,
                            size: 14,
                            color: context.colors.primary,
                          ),
                          label: Text(h),
                          visualDensity: VisualDensity.compact,
                        ),
                    ],
                  ),
                  const SizedBox(height: 18),
                  _InfoTile(
                    icon: LucideIcons.calendarDays,
                    title: 'Best time to visit',
                    body: d.bestTime,
                  ),
                  _InfoTile(
                    icon: LucideIcons.bus,
                    title: 'Getting there',
                    body: d.gettingThere,
                  ),
                  _InfoTile(
                    icon: LucideIcons.lightbulb,
                    title: 'Travel tip',
                    body: d.travelTip,
                  ),
                ],
              ),
            ),
          ),
          SliverToBoxAdapter(
            child: SectionHeader(title: 'Trips to ${d.name} on TripMate'),
          ),
          SliverToBoxAdapter(
            child: _TripsSection(destination: d, trips: trips),
          ),
          SliverToBoxAdapter(child: _Credit(credit: d.credit)),
          const SliverToBoxAdapter(child: SizedBox(height: 24)),
        ],
      ),
      bottomNavigationBar: SafeArea(
        minimum: const EdgeInsets.fromLTRB(20, 8, 20, 12),
        child: FilledButton.icon(
          key: const Key('plan-trip-to-destination'),
          style: FilledButton.styleFrom(minimumSize: const Size.fromHeight(52)),
          onPressed: () => context.push(
            AppRoutes.createTripFor(
              destination: d.tripDestination,
              category: d.category,
            ),
          ),
          icon: const Icon(LucideIcons.plus, size: 20),
          label: Text('Plan a trip to ${d.name}'),
        ),
      ),
    );
  }
}

class _GuideNote extends StatelessWidget {
  const _GuideNote();

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: context.palette.surfaceAlt,
        borderRadius: BorderRadius.circular(12),
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Icon(LucideIcons.bookOpen, size: 18, color: context.palette.muted),
          const SizedBox(width: 10),
          Expanded(
            child: Text(
              'TripMate travel guide: general information, not live data. '
              'Check local conditions, permits and weather before you go.',
              style: context.text.bodySmall?.copyWith(
                color: context.palette.muted,
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _InfoTile extends StatelessWidget {
  const _InfoTile({
    required this.icon,
    required this.title,
    required this.body,
  });

  final IconData icon;
  final String title;
  final String body;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 10),
      child: AppCard(
        padding: const EdgeInsets.all(14),
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Container(
              width: 36,
              height: 36,
              decoration: BoxDecoration(
                color: context.colors.primary.withValues(alpha: 0.12),
                borderRadius: BorderRadius.circular(10),
              ),
              child: Icon(icon, size: 18, color: context.colors.primary),
            ),
            const SizedBox(width: 12),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(title, style: context.text.titleSmall),
                  const SizedBox(height: 2),
                  Text(body, style: context.text.bodyMedium),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _TripsSection extends StatelessWidget {
  const _TripsSection({required this.destination, required this.trips});

  final FeaturedDestination destination;
  final ({List<Trip> mine, List<Trip> public}) trips;

  @override
  Widget build(BuildContext context) {
    final all = [
      for (final t in trips.mine) (trip: t, mine: true),
      for (final t in trips.public) (trip: t, mine: false),
    ];
    if (all.isEmpty) {
      return Padding(
        padding: AppSpacing.screen,
        child: AppCard(
          child: Row(
            children: [
              Icon(LucideIcons.mapPinned, color: context.palette.muted),
              const SizedBox(width: 12),
              Expanded(
                child: Text(
                  'No trips to ${destination.name} on TripMate yet. '
                  'Plan one and invite your friends.',
                  key: const Key('no-destination-trips'),
                  style: context.text.bodyMedium?.copyWith(
                    color: context.palette.muted,
                  ),
                ),
              ),
            ],
          ),
        ),
      );
    }
    return SizedBox(
      height: 228,
      child: ListView.separated(
        padding: AppSpacing.screen,
        scrollDirection: Axis.horizontal,
        itemCount: all.length,
        separatorBuilder: (_, _) => const SizedBox(width: 12),
        itemBuilder: (context, i) {
          final e = all[i];
          return TripMiniCard(
            trip: e.trip,
            onTap: () => context.push(
              e.mine
                  ? AppRoutes.trip(e.trip.id)
                  : AppRoutes.exploreTrip(e.trip.id),
            ),
          );
        },
      ),
    );
  }
}

class _Credit extends StatelessWidget {
  const _Credit({required this.credit});
  final PhotoCredit credit;

  @override
  Widget build(BuildContext context) {
    final style = context.text.bodySmall?.copyWith(
      color: context.palette.muted,
    );
    return Padding(
      padding: const EdgeInsets.fromLTRB(20, 24, 20, 0),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            'Photo: ${credit.author} · ${credit.license} · via Wikimedia '
            'Commons (resized)',
            style: style,
          ),
          SelectableText(credit.sourceUrl, style: style),
        ],
      ),
    );
  }
}
