import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:material_ui/material_ui.dart';

import '../../../app/not_found_screen.dart';
import '../../../core/theme/app_colors.dart';
import '../../../core/theme/app_theme.dart';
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

class ExploreDestinationScreen extends ConsumerStatefulWidget {
  const ExploreDestinationScreen({super.key, required this.destinationId});
  final String destinationId;

  @override
  ConsumerState<ExploreDestinationScreen> createState() =>
      _ExploreDestinationScreenState();
}

class _ExploreDestinationScreenState
    extends ConsumerState<ExploreDestinationScreen> {
  bool _recorded = false;

  void _recordOnce(ExploreDestination d) {
    if (_recorded) return;
    _recorded = true;
    // After this frame: providers must not change while building.
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) ref.read(exploreRecentProvider.notifier).record(d.id);
    });
  }

  @override
  Widget build(BuildContext context) {
    final async = ref.watch(exploreDestinationProvider(widget.destinationId));
    return async.when(
      loading: () => Scaffold(appBar: AppBar(), body: const SkeletonList()),
      error: (e, _) => Scaffold(
        appBar: AppBar(),
        body: ErrorState(
          message: "Couldn't load this destination guide.",
          onRetry: () => ref.invalidate(exploreCatalogProvider),
        ),
      ),
      data: (d) {
        if (d == null) {
          return const NotFoundScreen(title: 'Destination not found');
        }
        _recordOnce(d);
        return _DestinationView(destination: d);
      },
    );
  }
}

class _DestinationView extends ConsumerWidget {
  const _DestinationView({required this.destination});
  final ExploreDestination destination;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final d = destination;
    final catalog = ref.watch(exploreCatalogProvider).requireValue;
    final shares = ref.watch(exploreSharesProvider(d.id)).value ?? const [];
    ExploreSource? src(String? id) => catalog.source(id);
    final bestTime = d.travelGuide('best_time');
    final budget = d.travelGuide('budget');
    final lang = ref.watch(exploreLanguageProvider);
    final s = ExploreStrings.of(lang);
    final name = d.nameIn(lang) ?? d.name;
    ExploreTrustLabel trust(ExploreGuide g) => _trust(g, src, lang);
    ExploreTrustLabel cited(String? sourceId) => ExploreTrustLabel(
      verification: ExploreVerification.sourceCited,
      source: src(sourceId),
      lang: lang,
    );
    final locationText = lang == ExploreLang.en
        ? '${d.locationLabel} · ${s.division(d.division)}'
        : switch ((d.locationLabelIn(lang), d.divisionIn(lang))) {
            (final l?, final v?) => '$l · ${s.division(v)}',
            _ => null,
          };

    return Scaffold(
      body: CustomScrollView(
        key: const Key('explore-destination-scroll'),
        slivers: [
          SliverAppBar(
            pinned: true,
            stretch: true,
            expandedHeight: 300,
            title: Text(name),
            actions: [
              ExploreSaveButton(destinationId: d.id),
              IconButton(
                key: const Key('explore-share'),
                tooltip: 'Share with trip members',
                onPressed: () => showShareWithTripSheet(context, d),
                icon: const Icon(LucideIcons.share2),
              ),
            ],
            flexibleSpace: FlexibleSpaceBar(
              collapseMode: CollapseMode.parallax,
              background: _PhotoGallery(destination: d),
            ),
          ),
          SliverToBoxAdapter(
            child: Padding(
              padding: const EdgeInsets.fromLTRB(20, 18, 20, 0),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    name,
                    key: const Key('explore-destination-name'),
                    style: exploreTextStyle(context.text.headlineSmall, lang),
                  ),
                  const SizedBox(height: 6),
                  Row(
                    children: [
                      Icon(
                        LucideIcons.mapPin,
                        size: 16,
                        color: context.palette.muted,
                      ),
                      const SizedBox(width: 6),
                      Expanded(
                        child: locationText == null
                            ? ExploreUnavailable(lang: lang)
                            : Text(
                                locationText,
                                key: const Key('explore-destination-location'),
                                style: exploreTextStyle(
                                  context.text.bodyMedium?.copyWith(
                                    color: context.palette.muted,
                                  ),
                                  lang,
                                ),
                              ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 14),
                  const ExploreLanguageSelector(),
                  const SizedBox(height: 14),
                  Wrap(
                    spacing: 8,
                    runSpacing: 8,
                    children: [
                      for (final id in d.categoryIds)
                        if (catalog.category(id) case final c?)
                          ActionChip(
                            avatar: Icon(exploreCategoryIcon(c.icon), size: 16),
                            label: Text(c.nameIn(lang) ?? c.name),
                            onPressed: () => context.push(
                              ExploreBdRoutes.gallery(category: c.id),
                            ),
                          ),
                    ],
                  ),
                  const SizedBox(height: 16),
                  _ActionsRow(destination: d, strings: s),
                ],
              ),
            ),
          ),
          if (d.introduction.isNotEmpty)
            _Section(
              key: const Key('explore-section-introduction'),
              title: s.introduction,
              lang: lang,
              icon: LucideIcons.bookOpen,
              trust: cited(d.introSourceId),
              child: _Paragraphs(d.introductionIn(lang), lang: lang),
            ),
          if (d.history.isNotEmpty)
            _Section(
              key: const Key('explore-section-history'),
              title: s.history,
              lang: lang,
              icon: LucideIcons.history,
              trust: cited(d.historySourceId),
              child: _Paragraphs(d.historyIn(lang), lang: lang),
            ),
          _Section(
            key: const Key('explore-section-famous'),
            title: s.whyFamous,
            lang: lang,
            icon: LucideIcons.sparkles,
            trust: ExploreTrustLabel(
              verification: ExploreVerification.unverified,
              lang: lang,
            ),
            child: ExploreLocalizedText(d.whyFamousIn(lang), lang: lang),
          ),
          if (bestTime != null)
            _Section(
              key: const Key('explore-section-best-time'),
              title: s.bestTime,
              lang: lang,
              icon: LucideIcons.calendarDays,
              trust: trust(bestTime),
              child: ExploreLocalizedText(bestTime.bodyIn(lang), lang: lang),
            ),
          if (d.activities.isNotEmpty)
            _Section(
              key: const Key('explore-section-activities'),
              title: s.activities,
              lang: lang,
              icon: LucideIcons.footprints,
              trust: trust(d.activities.first),
              child: d.activities.any((a) => a.titleIn(lang) == null)
                  ? ExploreUnavailable(lang: lang)
                  : Wrap(
                      spacing: 8,
                      runSpacing: 8,
                      children: [
                        for (final a in d.activities)
                          Chip(
                            label: Text(a.titleIn(lang)!),
                            visualDensity: VisualDensity.compact,
                          ),
                      ],
                    ),
            ),
          if (d.attractions.isNotEmpty)
            _Section(
              key: const Key('explore-section-attractions'),
              title: s.attractions,
              lang: lang,
              icon: LucideIcons.mapPinned,
              trust: Text(
                s.distanceNote,
                style: exploreTextStyle(
                  context.text.labelSmall?.copyWith(
                    color: context.palette.muted,
                  ),
                  lang,
                ),
              ),
              padChild: false,
              child: SizedBox(
                height: 218,
                child: ListView.separated(
                  key: const Key('explore-attractions-list'),
                  scrollDirection: Axis.horizontal,
                  padding: AppSpacing.screen,
                  itemCount: d.attractions.length,
                  separatorBuilder: (_, _) => const SizedBox(width: 12),
                  itemBuilder: (context, i) => _AttractionCard(
                    destination: d,
                    attraction: d.attractions[i],
                    lang: lang,
                  ),
                ),
              ),
            ),
          if (d.transport.isNotEmpty)
            _Section(
              key: const Key('explore-section-transport'),
              title: s.transport,
              lang: lang,
              icon: LucideIcons.route,
              trust: trust(d.transport.first),
              child: Column(
                children: [
                  for (final t in d.transport)
                    _GuideRow(icon: _modeIcon(t.kind), guide: t, lang: lang),
                ],
              ),
            ),
          if (d.accommodation.isNotEmpty)
            _Section(
              key: const Key('explore-section-stay'),
              title: s.stay,
              lang: lang,
              icon: LucideIcons.bedDouble,
              trust: trust(d.accommodation.first),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  for (final g in d.accommodation)
                    ExploreLocalizedText(g.bodyIn(lang), lang: lang),
                ],
              ),
            ),
          if (d.food.isNotEmpty)
            _Section(
              key: const Key('explore-section-food'),
              title: s.food,
              lang: lang,
              icon: LucideIcons.utensils,
              trust: trust(d.food.first),
              child: Column(
                children: [
                  for (final g in d.food)
                    _GuideRow(icon: LucideIcons.chefHat, guide: g, lang: lang),
                ],
              ),
            ),
          _Section(
            key: const Key('explore-section-budget'),
            title: s.budget,
            lang: lang,
            icon: LucideIcons.wallet,
            trust: budget == null ? null : trust(budget),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                ExploreLocalizedText(
                  budget == null ? s.noPrices : budget.bodyIn(lang),
                  lang: lang,
                ),
                const SizedBox(height: 12),
                OutlinedButton.icon(
                  key: const Key('explore-open-budget'),
                  onPressed: () => context.push(ExploreBdRoutes.budget(d.id)),
                  icon: const Icon(LucideIcons.calculator, size: 18),
                  label: Text(s.openBudget),
                ),
              ],
            ),
          ),
          if (d.safety.isNotEmpty)
            _Section(
              key: const Key('explore-section-safety'),
              title: s.safety,
              lang: lang,
              icon: LucideIcons.shieldAlert,
              trust: trust(d.safety.first),
              child: Column(
                children: [
                  for (final g in d.safety)
                    _GuideRow(
                      icon: LucideIcons.circleCheck,
                      guide: g,
                      lang: lang,
                    ),
                ],
              ),
            ),
          _Section(
            key: const Key('explore-section-map'),
            title: s.map,
            lang: lang,
            icon: LucideIcons.map,
            trust: d.location == null ? null : cited(d.coordinatesSourceId),
            child: ExploreLocationPanel(
              name: name,
              lang: lang,
              point: d.location,
              others: [
                for (final x in catalog.destinations)
                  if (x.id != d.id) ?x.location,
              ],
            ),
          ),
          if (shares.isNotEmpty)
            _Section(
              key: const Key('explore-section-shares'),
              title: s.shares,
              lang: lang,
              icon: LucideIcons.users,
              child: Column(
                children: [for (final s in shares) ExploreShareChip(share: s)],
              ),
            ),
          _Section(
            key: const Key('explore-section-sources'),
            title: s.sources,
            lang: lang,
            icon: LucideIcons.library,
            child: _Sources(destination: d, catalog: catalog, strings: s),
          ),
          const SliverToBoxAdapter(child: SizedBox(height: 24)),
        ],
      ),
      bottomNavigationBar: SafeArea(
        minimum: const EdgeInsets.fromLTRB(20, 8, 20, 12),
        child: FilledButton.icon(
          key: const Key('explore-plan-trip'),
          onPressed: () => context.push(planTripRoute(d)),
          icon: const Icon(LucideIcons.plane),
          label: Text(s.planTrip(name)),
        ),
      ),
    );
  }

  static ExploreTrustLabel _trust(
    ExploreGuide g,
    ExploreSource? Function(String?) src,
    ExploreLang lang,
  ) => ExploreTrustLabel(
    verification: g.verification,
    source: src(g.sourceId),
    lastVerifiedOn: g.lastVerifiedOn,
    lang: lang,
  );

  static IconData _modeIcon(String? mode) => switch (mode) {
    'air' => LucideIcons.plane,
    'rail' => LucideIcons.trainFront,
    'road' => LucideIcons.bus,
    'water' => LucideIcons.ship,
    'local' => LucideIcons.car,
    _ => LucideIcons.route,
  };
}

class _ActionsRow extends StatelessWidget {
  const _ActionsRow({required this.destination, required this.strings});
  final ExploreDestination destination;
  final ExploreStrings strings;

  @override
  Widget build(BuildContext context) {
    final d = destination;
    Widget action(Key key, IconData icon, String label, VoidCallback onTap) =>
        Expanded(
          child: InkWell(
            key: key,
            onTap: onTap,
            borderRadius: BorderRadius.circular(AppRadius.md),
            child: Padding(
              padding: const EdgeInsets.symmetric(vertical: 8),
              child: Column(
                children: [
                  Icon(icon, color: context.colors.primary),
                  const SizedBox(height: 6),
                  Text(
                    label,
                    textAlign: TextAlign.center,
                    maxLines: 2,
                    style: context.text.labelSmall,
                  ),
                ],
              ),
            ),
          ),
        );
    return Container(
      decoration: BoxDecoration(
        color: context.colors.surfaceContainerHighest.withValues(alpha: 0.5),
        borderRadius: BorderRadius.circular(AppRadius.lg),
      ),
      padding: const EdgeInsets.symmetric(horizontal: 4, vertical: 6),
      child: Row(
        children: [
          action(
            const Key('explore-action-itinerary'),
            LucideIcons.calendarPlus,
            strings.addToItinerary,
            () => showAddToItinerarySheet(context, d),
          ),
          action(
            const Key('explore-action-share'),
            LucideIcons.share2,
            strings.shareWithTrip,
            () => showShareWithTripSheet(context, d),
          ),
          action(
            const Key('explore-action-budget'),
            LucideIcons.calculator,
            strings.budgetEstimator,
            () => context.push(ExploreBdRoutes.budget(d.id)),
          ),
        ],
      ),
    );
  }
}

/// Swipeable photos with a counter and credit line.
class _PhotoGallery extends StatefulWidget {
  const _PhotoGallery({required this.destination});
  final ExploreDestination destination;

  @override
  State<_PhotoGallery> createState() => _PhotoGalleryState();
}

class _PhotoGalleryState extends State<_PhotoGallery> {
  int _page = 0;

  @override
  Widget build(BuildContext context) {
    final photos = widget.destination.photos;
    if (photos.isEmpty) return const ExplorePhotoView(photo: null);
    final current = photos[_page.clamp(0, photos.length - 1)];
    return Stack(
      fit: StackFit.expand,
      children: [
        PageView.builder(
          key: const Key('explore-photo-pager'),
          itemCount: photos.length,
          onPageChanged: (i) => setState(() => _page = i),
          itemBuilder: (_, i) => ExplorePhotoView(
            photo: photos[i],
            useThumb: false,
            semanticLabel: 'Photo ${i + 1} of ${widget.destination.name}',
          ),
        ),
        const IgnorePointer(
          child: DecoratedBox(
            decoration: BoxDecoration(
              gradient: LinearGradient(
                begin: Alignment.topCenter,
                end: Alignment.bottomCenter,
                stops: [0, 0.3, 0.7, 1],
                colors: [
                  Color(0x99000000),
                  Color(0x00000000),
                  Color(0x00000000),
                  Color(0xB3000000),
                ],
              ),
            ),
          ),
        ),
        Positioned(
          left: 16,
          right: 16,
          bottom: 12,
          child: IgnorePointer(
            child: Row(
              children: [
                Expanded(
                  child: Text(
                    '© ${current.credit}',
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(color: Colors.white70, fontSize: 11),
                  ),
                ),
                if (photos.length > 1)
                  Container(
                    key: const Key('explore-photo-counter'),
                    padding: const EdgeInsets.symmetric(
                      horizontal: 10,
                      vertical: 4,
                    ),
                    decoration: BoxDecoration(
                      color: Colors.black45,
                      borderRadius: BorderRadius.circular(AppRadius.pill),
                    ),
                    child: Text(
                      '${_page + 1} / ${photos.length}',
                      style: const TextStyle(
                        color: Colors.white,
                        fontSize: 12,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                  ),
              ],
            ),
          ),
        ),
      ],
    );
  }
}

class _Section extends StatelessWidget {
  const _Section({
    super.key,
    required this.title,
    required this.icon,
    required this.child,
    this.trust,
    this.padChild = true,
    this.lang = ExploreLang.en,
  });

  final ExploreLang lang;
  final String title;
  final IconData icon;
  final Widget child;
  final Widget? trust;
  final bool padChild;

  @override
  Widget build(BuildContext context) {
    return SliverToBoxAdapter(
      child: Padding(
        padding: const EdgeInsets.only(top: 26),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Padding(
              padding: AppSpacing.screen,
              child: Row(
                children: [
                  Icon(icon, size: 20, color: AppColors.accent),
                  const SizedBox(width: 10),
                  Expanded(
                    child: Text(
                      title,
                      style: exploreTextStyle(context.text.titleMedium, lang),
                    ),
                  ),
                ],
              ),
            ),
            const SizedBox(height: 10),
            padChild
                ? Padding(padding: AppSpacing.screen, child: child)
                : child,
            if (trust != null)
              Padding(
                padding: const EdgeInsets.fromLTRB(20, 10, 20, 0),
                child: trust,
              ),
          ],
        ),
      ),
    );
  }
}

class _Paragraphs extends StatelessWidget {
  const _Paragraphs(this.text, {required this.lang});
  final String? text;
  final ExploreLang lang;

  @override
  Widget build(BuildContext context) {
    final t = text;
    if (t == null) return ExploreUnavailable(lang: lang);
    final paras = t.split('\n\n').where((p) => p.trim().isNotEmpty);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        for (final p in paras)
          Padding(
            padding: const EdgeInsets.only(bottom: 8),
            child: Text(
              p.trim(),
              style: exploreTextStyle(context.text.bodyMedium, lang),
            ),
          ),
      ],
    );
  }
}

class _GuideRow extends StatelessWidget {
  const _GuideRow({
    required this.icon,
    required this.guide,
    required this.lang,
  });
  final IconData icon;
  final ExploreGuide guide;
  final ExploreLang lang;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 12),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Icon(icon, size: 18, color: context.colors.primary),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                ExploreLocalizedText(
                  guide.titleIn(lang),
                  lang: lang,
                  style: context.text.titleSmall,
                ),
                const SizedBox(height: 2),
                ExploreLocalizedText(guide.bodyIn(lang), lang: lang),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

class _AttractionCard extends StatelessWidget {
  const _AttractionCard({
    required this.destination,
    required this.attraction,
    required this.lang,
  });
  final ExploreDestination destination;
  final ExploreAttraction attraction;
  final ExploreLang lang;

  @override
  Widget build(BuildContext context) {
    final a = attraction;
    final distance = straightLineLabel(
      destination.location,
      a.location,
      lang: lang,
    );
    return SizedBox(
      width: 200,
      child: Card(
        key: Key('explore-attraction-${a.id}'),
        margin: EdgeInsets.zero,
        elevation: 0,
        clipBehavior: Clip.antiAlias,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(AppRadius.lg),
          side: BorderSide(color: context.colors.outlineVariant),
        ),
        child: InkWell(
          onTap: () =>
              context.push(ExploreBdRoutes.attraction(destination.id, a.id)),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Expanded(
                child: ExplorePhotoView(
                  photo: a.photo,
                  semanticLabel: 'Photo of ${a.name}',
                ),
              ),
              Padding(
                padding: const EdgeInsets.fromLTRB(12, 10, 12, 12),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      a.nameIn(lang) ?? a.name,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: context.text.titleSmall,
                    ),
                    const SizedBox(height: 2),
                    Text(
                      distance ?? ExploreStrings.of(lang).distanceUnavailable,
                      maxLines: 1,
                      style: context.text.bodySmall?.copyWith(
                        color: context.palette.muted,
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _Sources extends StatelessWidget {
  const _Sources({
    required this.destination,
    required this.catalog,
    required this.strings,
  });
  final ExploreDestination destination;
  final ExploreCatalog catalog;
  final ExploreStrings strings;

  @override
  Widget build(BuildContext context) {
    final d = destination;
    final small = context.text.bodySmall;
    final muted = small?.copyWith(color: context.palette.muted);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          d.lastVerifiedOn == null
              ? strings.notVerified
              : strings.lastVerified('${d.lastVerifiedOn}'),
          style: exploreTextStyle(muted, strings.lang),
        ),
        const SizedBox(height: 10),
        for (final id in d.sourceIds)
          if (catalog.source(id) case final s?)
            ExploreLinkRow(
              icon: LucideIcons.bookOpen,
              label: '${s.title} · ${s.license}',
              url: s.url,
            ),
        const SizedBox(height: 6),
        for (final p in d.photos)
          ExploreLinkRow(
            icon: LucideIcons.camera,
            label: strings.photoCredit(p.credit),
            url: p.sourceUrl,
          ),
      ],
    );
  }
}
