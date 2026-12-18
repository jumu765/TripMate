import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:material_ui/material_ui.dart';

import '../../../core/theme/app_colors.dart';
import '../../../core/theme/app_theme.dart';
import '../../../core/widgets/common.dart';
import '../../../core/widgets/states.dart';
import '../data/explore_providers.dart';
import '../explore_bd_routes.dart';
import 'explore_widgets.dart';

/// The Explore Bangladesh section of the Home dashboard.
///
/// Self-contained: it only reads Explore Bangladesh providers and does not
/// depend on (or change) the Featured Destinations banner above it.
class ExploreBangladeshHomeSection extends ConsumerWidget {
  const ExploreBangladeshHomeSection({super.key});

  static const _maxCards = 10;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final catalog = ref.watch(exploreCatalogProvider);
    return Column(
      key: const Key('explore-bd-home'),
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        SectionHeader(
          title: 'Explore Bangladesh',
          actionLabel: 'View all',
          onAction: () => context.push(ExploreBdRoutes.gallery()),
        ),
        Padding(
          padding: const EdgeInsets.fromLTRB(20, 0, 20, 12),
          child: Text(
            'Beaches, hills, haors and heritage across all eight divisions.',
            style: context.text.bodySmall?.copyWith(
              color: context.palette.muted,
            ),
          ),
        ),
        catalog.when(
          loading: () => const _Loading(),
          error: (e, _) => Padding(
            padding: const EdgeInsets.symmetric(horizontal: 20),
            child: _LoadError(
              onRetry: () => ref.invalidate(exploreCatalogProvider),
            ),
          ),
          data: (c) {
            if (c.destinations.isEmpty) {
              return const EmptyState(
                compact: true,
                icon: LucideIcons.map,
                title: 'No destinations yet',
                message: 'Destination guides will appear here once published.',
              );
            }
            final picks = [
              ...c.popular,
              ...c.destinations.where((d) => d.popularityRank == null),
            ].take(_maxCards).toList();
            return Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                SizedBox(
                  height: 100,
                  child: ListView.separated(
                    key: const Key('explore-bd-home-categories'),
                    scrollDirection: Axis.horizontal,
                    padding: const EdgeInsets.symmetric(horizontal: 14),
                    itemCount: c.categories.length,
                    separatorBuilder: (_, _) => const SizedBox(width: 2),
                    itemBuilder: (context, i) => ExploreCategoryShortcut(
                      category: c.categories[i],
                      onTap: () => context.push(
                        ExploreBdRoutes.gallery(category: c.categories[i].id),
                      ),
                    ),
                  ),
                ),
                const SizedBox(height: 8),
                SizedBox(
                  height: 236,
                  child: ListView.separated(
                    key: const Key('explore-bd-home-cards'),
                    scrollDirection: Axis.horizontal,
                    padding: AppSpacing.screen,
                    itemCount: picks.length,
                    separatorBuilder: (_, _) => const SizedBox(width: 12),
                    itemBuilder: (context, i) => ExploreDestinationCard(
                      width: 200,
                      destination: picks[i],
                      category: c.category(picks[i].primaryCategoryId),
                      onTap: () => context.push(
                        ExploreBdRoutes.destination(picks[i].id),
                      ),
                    ),
                  ),
                ),
                Padding(
                  padding: const EdgeInsets.fromLTRB(20, 14, 20, 0),
                  child: OutlinedButton.icon(
                    key: const Key('explore-bd-view-all'),
                    onPressed: () => context.push(ExploreBdRoutes.gallery()),
                    icon: const Icon(LucideIcons.compass, size: 18),
                    label: Text(
                      'View All Destinations (${c.destinations.length})',
                    ),
                  ),
                ),
              ],
            );
          },
        ),
      ],
    );
  }
}

class _Loading extends StatelessWidget {
  const _Loading();

  @override
  Widget build(BuildContext context) {
    final color = context.colors.surfaceContainerHighest;
    return SizedBox(
      key: const Key('explore-bd-home-loading'),
      height: 236,
      child: ListView.separated(
        scrollDirection: Axis.horizontal,
        physics: const NeverScrollableScrollPhysics(),
        padding: AppSpacing.screen,
        itemCount: 3,
        separatorBuilder: (_, _) => const SizedBox(width: 12),
        itemBuilder: (_, _) => Container(
          width: 200,
          decoration: BoxDecoration(
            color: color,
            borderRadius: BorderRadius.circular(AppRadius.lg),
          ),
        ),
      ),
    );
  }
}

class _LoadError extends StatelessWidget {
  const _LoadError({required this.onRetry});
  final VoidCallback onRetry;

  @override
  Widget build(BuildContext context) {
    return Container(
      key: const Key('explore-bd-home-error'),
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: context.palette.negativeContainer,
        borderRadius: BorderRadius.circular(AppRadius.md),
      ),
      child: Row(
        children: [
          Icon(LucideIcons.cloudOff, color: context.palette.negative),
          const SizedBox(width: 12),
          const Expanded(child: Text("Couldn't load destination guides.")),
          TextButton(onPressed: onRetry, child: const Text('Retry')),
        ],
      ),
    );
  }
}
