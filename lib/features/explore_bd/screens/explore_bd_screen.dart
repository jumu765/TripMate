import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:material_ui/material_ui.dart';

import '../../../core/theme/app_colors.dart';
import '../../../core/theme/app_theme.dart';
import '../../../core/widgets/common.dart';
import '../../../core/widgets/states.dart';
import '../data/explore_models.dart';
import '../data/explore_providers.dart';
import '../explore_bd_routes.dart';
import '../logic/explore_logic.dart';
import '../widgets/explore_widgets.dart';

/// The Explore Bangladesh gallery: search, filters, featured, popular,
/// recently viewed and favourite destinations.
class ExploreBangladeshScreen extends ConsumerStatefulWidget {
  const ExploreBangladeshScreen({
    super.key,
    this.initialCategory,
    this.initialDivision,
    this.initialSavedOnly = false,
  });

  final String? initialCategory;
  final String? initialDivision;
  final bool initialSavedOnly;

  @override
  ConsumerState<ExploreBangladeshScreen> createState() =>
      _ExploreBangladeshScreenState();
}

class _ExploreBangladeshScreenState
    extends ConsumerState<ExploreBangladeshScreen> {
  late ExploreFilter _filter = ExploreFilter(
    categoryId: widget.initialCategory,
    division: exploreDivisions.contains(widget.initialDivision)
        ? widget.initialDivision
        : null,
    savedOnly: widget.initialSavedOnly,
  );
  final _search = TextEditingController();
  bool _grid = true;

  @override
  void dispose() {
    _search.dispose();
    super.dispose();
  }

  void _set(ExploreFilter f) => setState(() => _filter = f);

  void _open(ExploreDestination d) =>
      context.push(ExploreBdRoutes.destination(d.id));

  @override
  Widget build(BuildContext context) {
    final catalog = ref.watch(exploreCatalogProvider);
    return Scaffold(
      appBar: AppBar(
        title: const Text('Explore Bangladesh'),
        actions: [
          IconButton(
            key: const Key('explore-bd-layout'),
            tooltip: _grid ? 'Show as list' : 'Show as grid',
            onPressed: () => setState(() => _grid = !_grid),
            icon: Icon(_grid ? LucideIcons.list : LucideIcons.layoutGrid),
          ),
        ],
      ),
      body: catalog.when(
        loading: () => const SkeletonList(count: 6),
        error: (e, _) => ErrorState(
          message:
              "Couldn't load destination guides. Check your connection "
              'and try again.',
          onRetry: () => ref.invalidate(exploreCatalogProvider),
        ),
        data: (c) => RefreshIndicator(
          onRefresh: () async {
            ref.invalidate(exploreCatalogProvider);
            ref.invalidate(exploreSavedProvider);
            ref.invalidate(exploreRecentProvider);
            await ref.read(exploreCatalogProvider.future);
          },
          child: _body(c),
        ),
      ),
    );
  }

  Widget _body(ExploreCatalog c) {
    final saved = ref.watch(exploreSavedProvider).value ?? const [];
    final recent = ref.watch(exploreRecentProvider).value ?? const [];
    final results = filterDestinations(c, _filter, saved: saved.toSet());
    final browsing = !_filter.isActive;
    final width = MediaQuery.sizeOf(context).width;

    return CustomScrollView(
      key: const Key('explore-bd-scroll'),
      slivers: [
        SliverToBoxAdapter(
          child: Padding(
            padding: const EdgeInsets.fromLTRB(20, 8, 20, 4),
            child: TextField(
              key: const Key('explore-bd-search'),
              controller: _search,
              textInputAction: TextInputAction.search,
              onChanged: (v) => _set(_filter.copyWith(text: v)),
              decoration: InputDecoration(
                hintText: 'Search by place, district or attraction',
                prefixIcon: const Icon(LucideIcons.search),
                suffixIcon: _search.text.isEmpty
                    ? null
                    : IconButton(
                        tooltip: 'Clear search',
                        icon: const Icon(LucideIcons.x),
                        onPressed: () {
                          _search.clear();
                          _set(_filter.copyWith(text: ''));
                        },
                      ),
              ),
            ),
          ),
        ),
        SliverToBoxAdapter(
          child: SizedBox(
            height: 100,
            child: ListView.separated(
              key: const Key('explore-bd-categories'),
              scrollDirection: Axis.horizontal,
              padding: const EdgeInsets.symmetric(horizontal: 14),
              itemCount: c.categories.length,
              separatorBuilder: (_, _) => const SizedBox(width: 2),
              itemBuilder: (context, i) {
                final cat = c.categories[i];
                final on = _filter.categoryId == cat.id;
                return ExploreCategoryShortcut(
                  category: cat,
                  selected: on,
                  onTap: () => _set(
                    _filter.copyWith(categoryId: () => on ? null : cat.id),
                  ),
                );
              },
            ),
          ),
        ),
        SliverToBoxAdapter(child: _filterRow(saved.length)),
        if (browsing) ..._browseSections(c, recent, saved),
        SliverToBoxAdapter(
          child: SectionHeader(
            key: const Key('explore-bd-results-header'),
            title: browsing
                ? 'All destinations (${results.length})'
                : '${results.length} '
                      '${results.length == 1 ? 'destination' : 'destinations'}',
            actionLabel: browsing ? null : 'Clear filters',
            onAction: browsing
                ? null
                : () {
                    _search.clear();
                    _set(const ExploreFilter());
                  },
          ),
        ),
        if (results.isEmpty)
          SliverToBoxAdapter(
            child: EmptyState(
              key: const Key('explore-bd-empty'),
              compact: true,
              icon: _filter.savedOnly ? LucideIcons.heart : LucideIcons.searchX,
              title: _filter.savedOnly && saved.isEmpty
                  ? 'No favourites yet'
                  : 'No matching destinations',
              message: _filter.savedOnly && saved.isEmpty
                  ? 'Tap the heart on any destination to save it here.'
                  : 'Try another name, district or attraction, or clear the '
                        'filters.',
            ),
          )
        else if (_grid)
          SliverPadding(
            padding: const EdgeInsets.fromLTRB(20, 0, 20, 32),
            sliver: SliverGrid.builder(
              key: const Key('explore-bd-grid'),
              gridDelegate: SliverGridDelegateWithMaxCrossAxisExtent(
                maxCrossAxisExtent: 240,
                mainAxisSpacing: 14,
                crossAxisSpacing: 14,
                childAspectRatio: width < 360 ? 0.72 : 0.8,
              ),
              itemCount: results.length,
              itemBuilder: (context, i) => ExploreDestinationCard(
                destination: results[i],
                category: c.category(results[i].primaryCategoryId),
                onTap: () => _open(results[i]),
              ),
            ),
          )
        else
          SliverPadding(
            padding: const EdgeInsets.fromLTRB(20, 0, 12, 32),
            sliver: SliverList.builder(
              key: const Key('explore-bd-list'),
              itemCount: results.length,
              itemBuilder: (context, i) => ExploreDestinationTile(
                destination: results[i],
                category: c.category(results[i].primaryCategoryId),
                onTap: () => _open(results[i]),
              ),
            ),
          ),
      ],
    );
  }

  Widget _filterRow(int savedCount) {
    return SizedBox(
      height: 48,
      child: ListView(
        scrollDirection: Axis.horizontal,
        padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 4),
        children: [
          FilterChip(
            key: const Key('explore-bd-saved-filter'),
            avatar: Icon(
              _filter.savedOnly ? Icons.favorite : Icons.favorite_border,
              size: 16,
              color: AppColors.accent,
            ),
            label: Text('Favourites ($savedCount)'),
            selected: _filter.savedOnly,
            showCheckmark: false,
            onSelected: (v) => _set(_filter.copyWith(savedOnly: v)),
          ),
          const SizedBox(width: 8),
          for (final division in exploreDivisions) ...[
            ChoiceChip(
              key: Key('explore-bd-division-$division'),
              label: Text(division),
              selected: _filter.division == division,
              onSelected: (on) =>
                  _set(_filter.copyWith(division: () => on ? division : null)),
            ),
            const SizedBox(width: 8),
          ],
        ],
      ),
    );
  }

  List<Widget> _browseSections(
    ExploreCatalog c,
    List<String> recent,
    List<String> saved,
  ) {
    Widget row(String title, Key key, List<ExploreDestination> items) =>
        SliverToBoxAdapter(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              SectionHeader(title: title),
              SizedBox(
                height: 220,
                child: ListView.separated(
                  key: key,
                  scrollDirection: Axis.horizontal,
                  padding: AppSpacing.screen,
                  itemCount: items.length,
                  separatorBuilder: (_, _) => const SizedBox(width: 12),
                  itemBuilder: (context, i) => ExploreDestinationCard(
                    width: 180,
                    destination: items[i],
                    category: c.category(items[i].primaryCategoryId),
                    onTap: () => _open(items[i]),
                  ),
                ),
              ),
            ],
          ),
        );

    final recentItems = c.pick(recent).take(10).toList();
    final savedItems = c.pick(saved).take(10).toList();
    return [
      if (recentItems.isNotEmpty)
        row('Recently viewed', const Key('explore-bd-recent'), recentItems),
      row('Featured', const Key('explore-bd-featured'), c.featured),
      row(
        'Popular destinations',
        const Key('explore-bd-popular'),
        c.popular.take(12).toList(),
      ),
      if (savedItems.isNotEmpty)
        row('Your favourites', const Key('explore-bd-favourites'), savedItems),
      SliverToBoxAdapter(
        child: Padding(
          padding: const EdgeInsets.fromLTRB(20, 12, 20, 0),
          child: Text(
            'Featured and popular lists are curated by TripMate, not based '
            'on bookings or reviews.',
            style: context.text.labelSmall?.copyWith(
              color: context.palette.muted,
            ),
          ),
        ),
      ),
    ];
  }
}
