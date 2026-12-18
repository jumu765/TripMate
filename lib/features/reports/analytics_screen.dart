import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:intl/intl.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:material_ui/material_ui.dart';

import '../../core/logic/budget_calculator.dart';
import '../../core/theme/app_colors.dart';
import '../../core/utils/formatters.dart';
import '../../core/widgets/common.dart';
import '../../core/widgets/states.dart';
import '../../data/models/expense.dart';
import '../../data/models/trip.dart';
import '../../data/repositories/selectors.dart';
import 'widgets/charts.dart';

/// Expense analytics for one trip ([tripId]) or across all of the user's
/// trips: category breakdown, member contributions, budget vs actual and
/// spending over time.
class AnalyticsScreen extends ConsumerStatefulWidget {
  const AnalyticsScreen({super.key, this.tripId});
  final String? tripId;

  @override
  ConsumerState<AnalyticsScreen> createState() => _AnalyticsScreenState();
}

class _AnalyticsScreenState extends ConsumerState<AnalyticsScreen> {
  late String? _tripId = widget.tripId;

  @override
  Widget build(BuildContext context) {
    final trips = ref.watch(myTripsProvider);
    final trip = _tripId == null ? null : ref.watch(tripByIdProvider(_tripId!));
    final expenses = trip == null
        ? ref.watch(myExpensesProvider)
        : ref.watch(tripExpensesProvider(trip.id));
    final me = ref.watch(currentUserIdProvider);

    final total = BudgetSummary.totalSpent(expenses);
    final byCategory = <ExpenseCategory, int>{};
    for (final e in expenses) {
      byCategory[e.category] = (byCategory[e.category] ?? 0) + e.amountCents;
    }
    final largest = expenses.isEmpty
        ? null
        : expenses.reduce((a, b) => a.amountCents >= b.amountCents ? a : b);

    return Scaffold(
      appBar: AppBar(
        title: Text(trip == null ? 'Expense analytics' : 'Trip report'),
      ),
      body: ListView(
        padding: const EdgeInsets.only(bottom: 32),
        children: [
          // ---- Scope ----
          if (widget.tripId == null)
            FilterChipsRow<String?>(
              options: [null, ...trips.map((t) => t.id)],
              selected: _tripId,
              labelOf: (id) => id == null
                  ? 'All trips'
                  : trips.firstWhere((t) => t.id == id).title,
              onSelected: (id) => setState(() => _tripId = id),
            )
          else if (trip != null)
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 20),
              child: Text(
                trip.title,
                style: context.text.titleMedium?.copyWith(
                  color: context.palette.muted,
                ),
              ),
            ),
          const SizedBox(height: 12),
          if (expenses.isEmpty)
            const EmptyState(
              icon: LucideIcons.chartPie,
              title: 'No data yet',
              message: 'Charts appear once expenses have been added.',
            )
          else ...[
            // ---- Key stats ----
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 20),
              child: GridView.count(
                crossAxisCount: 2,
                shrinkWrap: true,
                physics: const NeverScrollableScrollPhysics(),
                mainAxisSpacing: 10,
                crossAxisSpacing: 10,
                childAspectRatio: 1.3,
                children: [
                  StatTile(
                    label: 'Total spent',
                    value: Money.format(total),
                    caption: '${expenses.length} expenses',
                  ),
                  StatTile(
                    label: trip == null ? 'Across trips' : 'Per person',
                    value: trip == null
                        ? '${trips.length}'
                        : Money.format(
                            total ~/
                                (ref
                                    .watch(activeMembersProvider(trip.id))
                                    .length
                                    .clamp(1, 999)),
                          ),
                    caption: trip == null ? 'trips' : 'average share',
                    color: AppColors.accent,
                  ),
                  StatTile(
                    label: 'Per day',
                    value: trip == null
                        ? '—'
                        : Money.format(total ~/ trip.durationDays),
                    caption: trip == null
                        ? 'select a trip'
                        : '${trip.durationDays} days',
                    color: const Color(0xFF6366F1),
                  ),
                  StatTile(
                    label: 'Largest expense',
                    value: Money.format(largest!.amountCents),
                    caption: largest.title,
                    color: context.palette.warning,
                  ),
                ],
              ),
            ),

            // ---- Budget vs actual ----
            const SectionHeader(title: 'Budget vs actual'),
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 20),
              child: trip != null
                  ? _TripBudgetCard(trip: trip, spentCents: total)
                  : AppCard(
                      child: GroupedBarChart(
                        seriesLabels: const ['Budget', 'Actual'],
                        seriesColors: [
                          context.colors.primary.withValues(alpha: 0.35),
                          AppColors.accent,
                        ],
                        entries: [
                          for (final t in trips.where(
                            (t) => t.status != TripStatus.cancelled,
                          ))
                            BarEntry(_short(t.title), [
                              t.budgetCents,
                              ref
                                  .watch(tripExpensesProvider(t.id))
                                  .fold(0, (a, e) => a + e.amountCents),
                            ]),
                        ],
                      ),
                    ),
            ),

            // ---- Categories ----
            const SectionHeader(title: 'Spending by category'),
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 20),
              child: AppCard(child: CategoryDonut(totals: byCategory)),
            ),

            // ---- Members ----
            SectionHeader(
              title: trip == null
                  ? 'Your contribution by trip'
                  : 'Member contributions',
            ),
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 20),
              child: AppCard(
                child: trip == null
                    ? GroupedBarChart(
                        seriesLabels: const ['You paid', 'Your share'],
                        seriesColors: [
                          context.colors.primary,
                          AppColors.accent,
                        ],
                        entries: [
                          for (final t in trips)
                            if (ref
                                .watch(tripExpensesProvider(t.id))
                                .isNotEmpty)
                              BarEntry(_short(t.title), [
                                ref
                                    .watch(tripExpensesProvider(t.id))
                                    .where((e) => e.paidBy == me)
                                    .fold(0, (a, e) => a + e.amountCents),
                                ref
                                    .watch(tripExpensesProvider(t.id))
                                    .fold(0, (a, e) => a + e.shareOf(me)),
                              ]),
                        ],
                      )
                    : GroupedBarChart(
                        seriesLabels: const ['Paid', 'Share'],
                        seriesColors: [
                          context.colors.primary,
                          AppColors.accent,
                        ],
                        entries: [
                          for (final b in ref.watch(
                            tripBalancesProvider(trip.id),
                          ))
                            BarEntry(
                              firstNameOf(
                                ref.watch(userByIdProvider(b.userId))?.name ??
                                    '?',
                              ),
                              [b.paidCents, b.shareCents],
                            ),
                        ],
                      ),
              ),
            ),

            // ---- Over time ----
            SectionHeader(
              title: trip == null ? 'Monthly spending' : 'Daily spending',
            ),
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 20),
              child: AppCard(
                child: GroupedBarChart(
                  seriesLabels: const ['Spent'],
                  seriesColors: [context.colors.primary],
                  height: 200,
                  entries: trip == null
                      ? _monthly(expenses)
                      : _daily(trip, expenses),
                ),
              ),
            ),
            const SizedBox(height: 16),
            const MockDataBanner(
              message:
                  'Charts are calculated on the device from demo data. They '
                  'will use live trip data once the backend is connected.',
            ),
          ],
        ],
      ),
    );
  }

  static String _short(String title) {
    final first = title.split(RegExp(r"[\s']")).first;
    return first.length > 9 ? '${first.substring(0, 8)}…' : first;
  }

  List<BarEntry> _monthly(List<Expense> expenses) {
    final now = DateTime.now();
    final fmt = DateFormat('MMM');
    return [
      for (var i = 5; i >= 0; i--)
        () {
          final m = DateTime(now.year, now.month - i);
          final sum = expenses
              .where((e) => e.date.year == m.year && e.date.month == m.month)
              .fold(0, (a, e) => a + e.amountCents);
          return BarEntry(fmt.format(m), [sum]);
        }(),
    ];
  }

  List<BarEntry> _daily(Trip trip, List<Expense> expenses) {
    final days = trip.durationDays.clamp(1, 14);
    return [
      for (var d = 0; d < days; d++)
        () {
          final day = Dates.dateOnly(trip.startDate.add(Duration(days: d)));
          final sum = expenses
              .where((e) => Dates.dateOnly(e.date) == day)
              .fold(0, (a, e) => a + e.amountCents);
          return BarEntry('D${d + 1}', [sum]);
        }(),
    ];
  }
}

class _TripBudgetCard extends ConsumerWidget {
  const _TripBudgetCard({required this.trip, required this.spentCents});
  final Trip trip;
  final int spentCents;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final planned = ref
        .watch(tripItineraryProvider(trip.id))
        .fold(0, (a, i) => a + i.estimatedCostCents);
    final budget = trip.budgetCents;
    final summary = BudgetSummary(budgetCents: budget, spentCents: spentCents);
    final over = summary.isOver;

    Widget row(String label, int cents, Color color, double fraction) =>
        Padding(
          padding: const EdgeInsets.symmetric(vertical: 8),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  Expanded(
                    child: Text(
                      label,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: context.text.labelLarge,
                    ),
                  ),
                  const SizedBox(width: 8),
                  Text(
                    Money.format(cents),
                    style: context.text.labelLarge?.copyWith(
                      fontWeight: FontWeight.w800,
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 6),
              ProgressBar(value: fraction, color: color, height: 10),
            ],
          ),
        );

    final maxV = [budget, spentCents, planned].reduce((a, b) => a > b ? a : b);
    double f(int v) => maxV == 0 ? 0 : v / maxV;

    return AppCard(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          row('Budget', budget, context.colors.primary, f(budget)),
          row(
            'Planned (itinerary estimates)',
            planned,
            const Color(0xFF6366F1),
            f(planned),
          ),
          row(
            'Actual spending',
            spentCents,
            over ? context.palette.negative : AppColors.accent,
            f(spentCents),
          ),
          const SizedBox(height: 8),
          Container(
            padding: const EdgeInsets.all(10),
            decoration: BoxDecoration(
              color: over
                  ? context.palette.negativeContainer
                  : context.palette.positiveContainer,
              borderRadius: BorderRadius.circular(10),
            ),
            child: Row(
              children: [
                Icon(
                  over ? LucideIcons.trendingUp : LucideIcons.trendingDown,
                  size: 18,
                  color: over
                      ? context.palette.negative
                      : context.palette.positive,
                ),
                const SizedBox(width: 8),
                Expanded(
                  child: Text(
                    budget == 0
                        ? 'No budget set for this trip.'
                        : over
                        ? 'Over budget by ${Money.format(summary.overByCents)}'
                        : '${Money.format(summary.remainingCents)} under budget '
                              '(${summary.usedPercent}% used)',
                    style: context.text.labelLarge?.copyWith(
                      color: over
                          ? context.palette.negative
                          : context.palette.positive,
                    ),
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}
