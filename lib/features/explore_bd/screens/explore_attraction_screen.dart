import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:material_ui/material_ui.dart';

import '../../../app/not_found_screen.dart';
import '../../../core/theme/app_colors.dart';
import '../../../core/widgets/states.dart';
import '../data/explore_models.dart';
import '../data/explore_providers.dart';
import '../explore_bd_routes.dart';
import '../explore_strings.dart';
import '../logic/explore_logic.dart';
import '../widgets/explore_language.dart';
import '../widgets/explore_location.dart';
import '../widgets/explore_photo.dart';
import '../widgets/explore_widgets.dart';
import 'explore_trip_sheets.dart';

/// Details of one attraction near a destination.
class ExploreAttractionScreen extends ConsumerWidget {
  const ExploreAttractionScreen({
    super.key,
    required this.destinationId,
    required this.attractionId,
  });

  final String destinationId;
  final String attractionId;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final async = ref.watch(exploreDestinationProvider(destinationId));
    return async.when(
      loading: () => Scaffold(appBar: AppBar(), body: const SkeletonList()),
      error: (e, _) => Scaffold(
        appBar: AppBar(),
        body: ErrorState(
          message: "Couldn't load this attraction.",
          onRetry: () => ref.invalidate(exploreCatalogProvider),
        ),
      ),
      data: (d) {
        final a = d?.attraction(attractionId);
        if (d == null || a == null) {
          return const NotFoundScreen(title: 'Attraction not found');
        }
        return _AttractionView(destination: d, attraction: a);
      },
    );
  }
}

class _AttractionView extends ConsumerWidget {
  const _AttractionView({required this.destination, required this.attraction});
  final ExploreDestination destination;
  final ExploreAttraction attraction;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final d = destination;
    final a = attraction;
    final catalog = ref.watch(exploreCatalogProvider).requireValue;
    final category = catalog.category(a.categoryId);
    final lang = ref.watch(exploreLanguageProvider);
    final bn = lang == ExploreLang.bn;
    final str = ExploreStrings.of(lang);
    final name = a.nameIn(lang) ?? a.name;
    final parent = d.nameIn(lang) ?? d.name;
    final distance = straightLineLabel(d.location, a.location, lang: lang);
    final district = d.districtIn(lang);
    final division = d.divisionIn(lang);
    final muted = context.text.bodySmall?.copyWith(
      color: context.palette.muted,
    );

    return Scaffold(
      body: CustomScrollView(
        slivers: [
          SliverAppBar(
            pinned: true,
            expandedHeight: a.photo == null ? null : 260,
            title: Text(name),
            flexibleSpace: a.photo == null
                ? null
                : FlexibleSpaceBar(
                    background: ExplorePhotoView(
                      photo: a.photo,
                      useThumb: false,
                      semanticLabel: 'Photo of ${a.name}',
                    ),
                  ),
          ),
          SliverPadding(
            padding: const EdgeInsets.fromLTRB(20, 18, 20, 24),
            sliver: SliverList.list(
              children: [
                Text(
                  name,
                  key: const Key('explore-attraction-name'),
                  style: exploreTextStyle(context.text.headlineSmall, lang),
                ),
                const SizedBox(height: 12),
                const ExploreLanguageSelector(),
                const SizedBox(height: 12),
                InkWell(
                  key: const Key('explore-attraction-parent'),
                  onTap: () => context.push(ExploreBdRoutes.destination(d.id)),
                  child: Row(
                    children: [
                      Icon(
                        LucideIcons.mapPin,
                        size: 16,
                        color: context.palette.muted,
                      ),
                      const SizedBox(width: 6),
                      Expanded(
                        child: ExploreLocalizedText(
                          district == null || division == null
                              ? null
                              : bn
                              ? '$parent-এর কাছে · $district, '
                                    '${str.division(division)}'
                              : 'Near $parent · $district, '
                                    '${str.division(division)}',
                          lang: lang,
                          style: context.text.bodyMedium?.copyWith(
                            color: context.palette.muted,
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
                if (category != null) ...[
                  const SizedBox(height: 12),
                  Align(
                    alignment: Alignment.centerLeft,
                    child: Chip(
                      avatar: Icon(
                        exploreCategoryIcon(category.icon),
                        size: 16,
                      ),
                      label: Text(category.nameIn(lang) ?? category.name),
                    ),
                  ),
                ],
                const SizedBox(height: 16),
                ExploreLocalizedText(
                  a.descriptionIn(lang),
                  key: const Key('explore-attraction-description'),
                  lang: lang,
                ),
                const SizedBox(height: 10),
                ExploreTrustLabel(
                  verification: a.verification,
                  source: catalog.source(a.descriptionSourceId),
                  lastVerifiedOn: a.lastVerifiedOn,
                  lang: lang,
                ),
                const SizedBox(height: 20),
                Row(
                  children: [
                    const Icon(
                      LucideIcons.ruler,
                      size: 18,
                      color: AppColors.accent,
                    ),
                    const SizedBox(width: 10),
                    Expanded(
                      child: Text(
                        bn
                            ? (distance == null
                                  ? '$parent থেকে দূরত্ব জানা নেই।'
                                  : '$parent থেকে: $distance।')
                            : (distance == null
                                  ? 'Distance from $parent: not available.'
                                  : 'From $parent: $distance.'),
                        key: const Key('explore-attraction-distance'),
                        style: exploreTextStyle(context.text.bodyMedium, lang),
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 4),
                Text(
                  bn
                      ? 'মানচিত্রের স্থানাঙ্ক থেকে হিসাব করা। সড়কপথের দূরত্ব ও '
                            'যাত্রার সময় হিসাব করা হয়নি।'
                      : 'Calculated from map coordinates. Road distance and '
                            'travel time are not estimated.',
                  style: exploreTextStyle(muted, lang),
                ),
                const SizedBox(height: 20),
                Text(
                  str.map,
                  style: exploreTextStyle(context.text.titleMedium, lang),
                ),
                const SizedBox(height: 10),
                ExploreLocationPanel(
                  name: name,
                  lang: lang,
                  point: a.location,
                  others: [?d.location],
                ),
                if (a.photo != null) ...[
                  const SizedBox(height: 16),
                  ExploreLinkRow(
                    icon: LucideIcons.camera,
                    label: str.photoCredit(a.photo!.credit),
                    url: a.photo!.sourceUrl,
                  ),
                ],
                if (catalog.source(a.descriptionSourceId) case final s?)
                  ExploreLinkRow(
                    icon: LucideIcons.bookOpen,
                    label: '${s.title} · ${s.license}',
                    url: s.url,
                  ),
              ],
            ),
          ),
        ],
      ),
      bottomNavigationBar: SafeArea(
        minimum: const EdgeInsets.fromLTRB(20, 8, 20, 12),
        child: FilledButton.icon(
          key: const Key('explore-attraction-add'),
          onPressed: () =>
              showAddToItinerarySheet(context, d, preselected: {a.id}),
          icon: const Icon(LucideIcons.calendarPlus),
          label: Text(
            bn ? 'ট্রিপের ভ্রমণসূচিতে যোগ করুন' : "Add to a trip's itinerary",
          ),
        ),
      ),
    );
  }
}
