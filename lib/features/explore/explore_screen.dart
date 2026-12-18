import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:material_ui/material_ui.dart';

import '../auth/guest_gate.dart';
import '../../app/routes.dart';
import '../../core/logic/budget_calculator.dart';
import '../../core/theme/app_colors.dart';
import '../../core/theme/app_theme.dart';
import '../../core/utils/formatters.dart';
import '../../core/widgets/common.dart';
import '../../core/widgets/states.dart';
import '../../core/widgets/trip_cover.dart';
import '../../core/widgets/visuals.dart';
import '../../data/models/trip.dart';
import '../../data/backend/backend.dart';
import '../../data/repositories/selectors.dart';
import '../trips/widgets/trip_card.dart';

enum DateFilter {
  any('Any time'),
  next30('Next 30 days'),
  next90('Next 3 months'),
  custom('Custom dates');

  const DateFilter(this.label);
  final String label;
}

enum RegionFilter {
  any('Anywhere'),
  bangladesh('Bangladesh'),
  international('International');

  const RegionFilter(this.label);
  final String label;
}

/// All Explore filters in one immutable object.
class ExploreFilters {
  const ExploreFilters({
    this.category,
    this.date = DateFilter.any,
    this.customRange,
    this.region = RegionFilter.any,
    this.maxBudgetCents,
  });

  final TripCategory? category;
  final DateFilter date;
  final DateTimeRange? customRange;
  final RegionFilter region;

  /// Maximum estimated cost per person, or null for no limit.
  final int? maxBudgetCents;

  int get activeCount =>
      (date != DateFilter.any ? 1 : 0) +
      (region != RegionFilter.any ? 1 : 0) +
      (maxBudgetCents != null ? 1 : 0);

  static const _international = ['Nepal', 'India', 'Bhutan', 'Thailand'];

  bool matches(Trip t, int memberCount, String query) {
    final q = query.trim().toLowerCase();
    if (q.isNotEmpty &&
        !t.title.toLowerCase().contains(q) &&
        !t.destination.toLowerCase().contains(q) &&
        !t.description.toLowerCase().contains(q)) {
      return false;
    }
    if (category != null && t.category != category) return false;
    final isIntl = _international.any((c) => t.destination.contains(c));
    if (region == RegionFilter.bangladesh && isIntl) return false;
    if (region == RegionFilter.international && !isIntl) return false;
    final today = Dates.today();
    switch (date) {
      case DateFilter.any:
        break;
      case DateFilter.next30:
        if (t.startDate.isAfter(today.add(const Duration(days: 30)))) {
          return false;
        }
      case DateFilter.next90:
        if (t.startDate.isAfter(today.add(const Duration(days: 90)))) {
          return false;
        }
      case DateFilter.custom:
        final r = customRange;
        if (r != null &&
            (t.startDate.isBefore(r.start) ||
                t.startDate.isAfter(r.end.add(const Duration(days: 1))))) {
          return false;
        }
    }
    if (maxBudgetCents != null) {
      final perPerson = BudgetSummary(
        budgetCents: t.budgetCents,
        spentCents: 0,
      ).perPerson(memberCount);
      if (perPerson > maxBudgetCents!) return false;
    }
    return true;
  }
}

class _Destination {
  const _Destination(this.name, this.region, this.category, this.style);
  final String name;
  final String region;
  final TripCategory category;
  final int style;
}

const _featured = [
  _Destination("Cox's Bazar", 'Chattogram', TripCategory.beach, 0),
  _Destination('Sajek', 'Rangamati', TripCategory.mountain, 6),
  _Destination('Sylhet', 'Tea & swamp forests', TripCategory.forest, 2),
  _Destination("Saint Martin's", 'Coral island', TripCategory.beach, 3),
  _Destination('Kathmandu', 'Nepal', TripCategory.cultural, 5),
  _Destination('Darjeeling', 'India', TripCategory.mountain, 1),
];

class ExploreScreen extends ConsumerStatefulWidget {
  const ExploreScreen({super.key});

  @override
  ConsumerState<ExploreScreen> createState() => _ExploreScreenState();
}

class _ExploreScreenState extends ConsumerState<ExploreScreen> {
  final _search = TextEditingController();
  ExploreFilters _filters = const ExploreFilters();

  @override
  void dispose() {
    _search.dispose();
    super.dispose();
  }

  Future<void> _openFilters() async {
    final result = await showModalBottomSheet<ExploreFilters>(
      context: context,
      isScrollControlled: true,
      builder: (_) => _FilterSheet(initial: _filters),
    );
    if (result != null) setState(() => _filters = result);
  }

  void _clearAll() {
    _search.clear();
    setState(() => _filters = const ExploreFilters());
  }

  @override
  Widget build(BuildContext context) {
    final trips = ref.watch(exploreTripsProvider);
    final results = trips
        .where(
          (t) => _filters.matches(
            t,
            ref.watch(tripMemberCountProvider(t.id)),
            _search.text,
          ),
        )
        .toList();
    // Custom tours someone selected this user for. Never in search results.
    final shared = ref.watch(sharedWithMeTripsProvider);
    final searching =
        _search.text.isNotEmpty ||
        _filters.category != null ||
        _filters.activeCount > 0;

    return Scaffold(
      body: SafeArea(
        bottom: false,
        child: RefreshIndicator(
          onRefresh: () => ref.read(backendProvider).refresh(),
          child: CustomScrollView(
            keyboardDismissBehavior: ScrollViewKeyboardDismissBehavior.onDrag,
            slivers: [
              SliverToBoxAdapter(
                child: Padding(
                  padding: const EdgeInsets.fromLTRB(20, 16, 20, 4),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Row(
                        children: [
                          Expanded(
                            child: Text(
                              'Explore',
                              style: context.text.headlineMedium,
                            ),
                          ),
                          const GuestAuthButtons(),
                        ],
                      ),
                      const SizedBox(height: 4),
                      Text(
                        'Find public trips and ask to join the group.',
                        style: context.text.bodyMedium?.copyWith(
                          color: context.palette.muted,
                        ),
                      ),
                    ],
                  ),
                ),
              ),
              SliverToBoxAdapter(
                child: Padding(
                  padding: const EdgeInsets.fromLTRB(20, 12, 20, 12),
                  child: Row(
                    children: [
                      Expanded(
                        child: TextField(
                          controller: _search,
                          onChanged: (_) => setState(() {}),
                          textInputAction: TextInputAction.search,
                          decoration: InputDecoration(
                            hintText: 'Search destinations or trips',
                            prefixIcon: const Icon(
                              LucideIcons.search,
                              size: 20,
                            ),
                            suffixIcon: _search.text.isEmpty
                                ? null
                                : IconButton(
                                    tooltip: 'Clear search',
                                    icon: const Icon(LucideIcons.x, size: 18),
                                    onPressed: () =>
                                        setState(() => _search.clear()),
                                  ),
                          ),
                        ),
                      ),
                      const SizedBox(width: 10),
                      Badge(
                        isLabelVisible: _filters.activeCount > 0,
                        label: Text('${_filters.activeCount}'),
                        backgroundColor: AppColors.accent,
                        child: IconButton.filledTonal(
                          tooltip: 'Filters',
                          style: IconButton.styleFrom(
                            minimumSize: const Size(54, 54),
                            shape: RoundedRectangleBorder(
                              borderRadius: BorderRadius.circular(AppRadius.md),
                            ),
                          ),
                          onPressed: _openFilters,
                          icon: const Icon(LucideIcons.slidersHorizontal),
                        ),
                      ),
                    ],
                  ),
                ),
              ),
              SliverToBoxAdapter(
                child: FilterChipsRow<TripCategory?>(
                  options: const [null, ...TripCategory.values],
                  selected: _filters.category,
                  labelOf: (c) => c?.label ?? 'All',
                  iconOf: (c) => c?.icon,
                  onSelected: (c) => setState(
                    () => _filters = ExploreFilters(
                      category: c,
                      date: _filters.date,
                      customRange: _filters.customRange,
                      region: _filters.region,
                      maxBudgetCents: _filters.maxBudgetCents,
                    ),
                  ),
                ),
              ),
              if (!searching) ...[
                const SliverToBoxAdapter(
                  child: SectionHeader(title: 'Featured destinations'),
                ),
                SliverToBoxAdapter(
                  child: SizedBox(
                    height: 150,
                    child: ListView.separated(
                      padding: AppSpacing.screen,
                      scrollDirection: Axis.horizontal,
                      itemCount: _featured.length,
                      separatorBuilder: (_, _) => const SizedBox(width: 12),
                      itemBuilder: (context, i) {
                        final d = _featured[i];
                        return _DestinationCard(
                          destination: d,
                          onTap: () {
                            _search.text = d.name;
                            setState(() {});
                          },
                        );
                      },
                    ),
                  ),
                ),
              ],
              if (!searching && shared.isNotEmpty) ...[
                const SliverToBoxAdapter(
                  child: SectionHeader(title: 'Shared with you'),
                ),
                SliverPadding(
                  padding: const EdgeInsets.fromLTRB(20, 0, 20, 8),
                  sliver: SliverList.separated(
                    key: const Key('explore-shared-with-you'),
                    itemCount: shared.length,
                    separatorBuilder: (_, _) => const SizedBox(height: 14),
                    itemBuilder: (context, i) => TripCard(
                      trip: shared[i],
                      showJoinStatus: true,
                      onTap: () =>
                          context.push(AppRoutes.exploreTrip(shared[i].id)),
                    ),
                  ),
                ),
              ],
              SliverToBoxAdapter(
                child: SectionHeader(
                  title: searching
                      ? '${results.length} trip${results.length == 1 ? '' : 's'} found'
                      : 'Recommended for you',
                  actionLabel: searching ? 'Clear filters' : null,
                  onAction: _clearAll,
                ),
              ),
              if (results.isEmpty)
                SliverToBoxAdapter(
                  child: EmptyState(
                    icon: LucideIcons.compass,
                    title: 'No trips match',
                    message:
                        'Try a different destination, or loosen the date and '
                        'budget filters.',
                    actionLabel: 'Clear filters',
                    onAction: _clearAll,
                    compact: true,
                  ),
                )
              else
                SliverPadding(
                  padding: const EdgeInsets.fromLTRB(20, 0, 20, 32),
                  sliver: SliverList.separated(
                    itemCount: results.length,
                    separatorBuilder: (_, _) => const SizedBox(height: 14),
                    itemBuilder: (context, i) => TripCard(
                      trip: results[i],
                      showJoinStatus: true,
                      onTap: () =>
                          context.push(AppRoutes.exploreTrip(results[i].id)),
                    ),
                  ),
                ),
            ],
          ),
        ),
      ),
    );
  }
}

class _DestinationCard extends StatelessWidget {
  const _DestinationCard({required this.destination, required this.onTap});
  final _Destination destination;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return SizedBox(
      width: 130,
      child: ClipRRect(
        borderRadius: BorderRadius.circular(AppRadius.lg),
        child: Stack(
          fit: StackFit.expand,
          children: [
            CoverArt(category: destination.category, style: destination.style),
            const DecoratedBox(
              decoration: BoxDecoration(
                gradient: LinearGradient(
                  begin: Alignment.topCenter,
                  end: Alignment.bottomCenter,
                  colors: [Color(0x00000000), Color(0x99000000)],
                ),
              ),
            ),
            Padding(
              padding: const EdgeInsets.all(12),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                mainAxisAlignment: MainAxisAlignment.end,
                children: [
                  Text(
                    destination.name,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: context.text.titleSmall?.copyWith(
                      color: Colors.white,
                    ),
                  ),
                  Text(
                    destination.region,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: context.text.labelSmall?.copyWith(
                      color: Colors.white70,
                    ),
                  ),
                ],
              ),
            ),
            Material(
              color: Colors.transparent,
              child: InkWell(onTap: onTap),
            ),
          ],
        ),
      ),
    );
  }
}

class _FilterSheet extends StatefulWidget {
  const _FilterSheet({required this.initial});
  final ExploreFilters initial;

  @override
  State<_FilterSheet> createState() => _FilterSheetState();
}

class _FilterSheetState extends State<_FilterSheet> {
  late DateFilter _date = widget.initial.date;
  late DateTimeRange? _range = widget.initial.customRange;
  late RegionFilter _region = widget.initial.region;
  late double _budget = (widget.initial.maxBudgetCents ?? _maxBudget) / 100;

  static const _maxBudget = 5000000; // ৳50,000 per person = "no limit"

  Future<void> _pickRange() async {
    final today = Dates.today();
    final picked = await showDateRangePicker(
      context: context,
      firstDate: today,
      lastDate: today.add(const Duration(days: 365)),
      initialDateRange: _range,
    );
    if (picked != null) {
      setState(() {
        _range = picked;
        _date = DateFilter.custom;
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    final noLimit = (_budget * 100).round() >= _maxBudget;
    return SafeArea(
      child: SingleChildScrollView(
        padding: const EdgeInsets.fromLTRB(20, 0, 20, 20),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text('Filters', style: context.text.titleLarge),
            const SizedBox(height: 16),
            const FieldLabel('When'),
            Wrap(
              spacing: 8,
              runSpacing: 8,
              children: [
                for (final d in DateFilter.values)
                  ChoiceChip(
                    label: Text(
                      d == DateFilter.custom && _range != null
                          ? Dates.range(_range!.start, _range!.end)
                          : d.label,
                    ),
                    selected: _date == d,
                    onSelected: (_) {
                      if (d == DateFilter.custom) {
                        _pickRange();
                      } else {
                        setState(() => _date = d);
                      }
                    },
                  ),
              ],
            ),
            const SizedBox(height: 18),
            const FieldLabel('Destination'),
            SegmentedButton<RegionFilter>(
              segments: [
                for (final r in RegionFilter.values)
                  ButtonSegment(value: r, label: Text(r.label)),
              ],
              selected: {_region},
              showSelectedIcon: false,
              onSelectionChanged: (s) => setState(() => _region = s.first),
            ),
            const SizedBox(height: 18),
            FieldLabel(
              'Budget per person',
              trailing: Text(
                noLimit
                    ? 'No limit'
                    : 'Up to ${Money.format((_budget * 100).round())}',
                style: context.text.labelLarge?.copyWith(
                  color: context.colors.primary,
                ),
              ),
            ),
            Slider(
              value: _budget,
              min: 1000,
              max: _maxBudget / 100,
              divisions: 49,
              label: noLimit
                  ? 'No limit'
                  : Money.format((_budget * 100).round()),
              onChanged: (v) => setState(() => _budget = v),
            ),
            const SizedBox(height: 16),
            Row(
              children: [
                Expanded(
                  child: OutlinedButton(
                    onPressed: () => Navigator.pop(
                      context,
                      ExploreFilters(category: widget.initial.category),
                    ),
                    child: const Text('Reset'),
                  ),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: FilledButton(
                    onPressed: () => Navigator.pop(
                      context,
                      ExploreFilters(
                        category: widget.initial.category,
                        date: _date,
                        customRange: _date == DateFilter.custom ? _range : null,
                        region: _region,
                        maxBudgetCents: noLimit
                            ? null
                            : (_budget * 100).round(),
                      ),
                    ),
                    child: const Text('Show trips'),
                  ),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }
}
