import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:material_ui/material_ui.dart';

import '../../app/routes.dart';
import '../../core/theme/app_colors.dart';
import '../../core/theme/app_theme.dart';
import '../../core/utils/formatters.dart';
import '../../core/widgets/common.dart';
import '../../core/widgets/states.dart';
import '../../core/widgets/visuals.dart';
import '../../data/models/expense.dart';
import '../../data/backend/backend.dart';
import '../../data/repositories/selectors.dart';
import 'widgets/expense_tile.dart';

/// The Expenses tab: the user's money picture across all trips.
class ExpensesOverviewScreen extends ConsumerWidget {
  const ExpensesOverviewScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final summary = ref.watch(myMoneySummaryProvider);
    final expenses = ref.watch(myExpensesProvider);
    final trips = ref.watch(myTripsProvider);
    final byCategory = <ExpenseCategory, int>{};
    for (final e in expenses) {
      byCategory[e.category] = (byCategory[e.category] ?? 0) + e.amountCents;
    }
    final categories = byCategory.entries.toList()
      ..sort((a, b) => b.value.compareTo(a.value));
    final catTotal = categories.fold(0, (a, e) => a + e.value);

    return Scaffold(
      appBar: AppBar(
        title: const Text('Expenses'),
        actions: [
          IconButton(
            tooltip: 'Analytics',
            icon: const Icon(LucideIcons.chartPie),
            onPressed: () => context.push(AppRoutes.analytics),
          ),
          IconButton(
            tooltip: 'Search expenses',
            icon: const Icon(LucideIcons.search),
            onPressed: () => context.push(AppRoutes.allExpenses),
          ),
        ],
      ),
      floatingActionButton: FloatingActionButton.extended(
        heroTag: 'expenses-fab',
        onPressed: () => context.push(AppRoutes.addExpense),
        icon: const Icon(LucideIcons.plus),
        label: const Text('Add expense'),
      ),
      body: RefreshIndicator(
        onRefresh: () => ref.read(backendProvider).refresh(),
        child: ListView(
          padding: const EdgeInsets.only(bottom: 110),
          children: [
            // ---- Balance hero ----
            Padding(
              padding: const EdgeInsets.fromLTRB(20, 8, 20, 0),
              child: _BalanceHero(summary: summary),
            ),
            const SizedBox(height: 12),
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 20),
              child: Row(
                children: [
                  Expanded(
                    child: StatTile(
                      label: 'Group spending',
                      value: Money.format(summary.totalSpentCents),
                      icon: LucideIcons.receipt,
                      caption: '${expenses.length} expenses',
                    ),
                  ),
                  const SizedBox(width: 10),
                  Expanded(
                    child: StatTile(
                      label: 'Your contribution',
                      value: Money.format(summary.myPaidCents),
                      icon: LucideIcons.wallet,
                      color: AppColors.accent,
                      caption:
                          'Your share ${Money.format(summary.myShareCents)}',
                    ),
                  ),
                ],
              ),
            ),
            const SizedBox(height: 12),
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 20),
              child: Row(
                children: [
                  Expanded(
                    child: _NavCard(
                      icon: LucideIcons.listFilter,
                      label: 'All expenses',
                      onTap: () => context.push(AppRoutes.allExpenses),
                    ),
                  ),
                  const SizedBox(width: 10),
                  Expanded(
                    child: _NavCard(
                      icon: LucideIcons.scale,
                      label: 'Balances',
                      badge: summary.pendingSettlements,
                      onTap: () => context.push(AppRoutes.balances),
                    ),
                  ),
                  const SizedBox(width: 10),
                  Expanded(
                    child: _NavCard(
                      icon: LucideIcons.chartColumn,
                      label: 'Analytics',
                      onTap: () => context.push(AppRoutes.analytics),
                    ),
                  ),
                ],
              ),
            ),

            // ---- Categories ----
            if (categories.isNotEmpty) ...[
              SectionHeader(
                title: 'By category',
                actionLabel: 'Charts',
                onAction: () => context.push(AppRoutes.analytics),
              ),
              Padding(
                padding: AppSpacing.screen,
                child: AppCard(
                  child: Column(
                    children: [
                      ClipRRect(
                        borderRadius: BorderRadius.circular(AppRadius.pill),
                        child: SizedBox(
                          height: 12,
                          child: Row(
                            children: [
                              for (final c in categories)
                                Expanded(
                                  flex: (c.value * 1000 ~/ catTotal).clamp(
                                    1,
                                    1000,
                                  ),
                                  child: Container(color: c.key.visual.color),
                                ),
                            ],
                          ),
                        ),
                      ),
                      const SizedBox(height: 14),
                      for (final c in categories.take(5))
                        Padding(
                          padding: const EdgeInsets.symmetric(vertical: 6),
                          child: Row(
                            children: [
                              IconBox(
                                icon: c.key.visual.icon,
                                color: c.key.visual.color,
                                size: 32,
                              ),
                              const SizedBox(width: 10),
                              Expanded(
                                child: Text(
                                  c.key.label,
                                  style: context.text.bodyMedium,
                                ),
                              ),
                              Text(
                                '${(c.value * 100 / catTotal).round()}%',
                                style: context.text.labelMedium?.copyWith(
                                  color: context.palette.muted,
                                ),
                              ),
                              const SizedBox(width: 12),
                              Text(
                                Money.format(c.value),
                                style: context.text.labelLarge,
                              ),
                            ],
                          ),
                        ),
                    ],
                  ),
                ),
              ),
            ],

            // ---- Per trip ----
            if (trips.isNotEmpty) ...[
              const SectionHeader(title: 'By trip'),
              SizedBox(
                height: 118,
                child: ListView.separated(
                  padding: AppSpacing.screen,
                  scrollDirection: Axis.horizontal,
                  itemCount: trips.length,
                  separatorBuilder: (_, _) => const SizedBox(width: 10),
                  itemBuilder: (context, i) =>
                      _TripMoneyCard(tripId: trips[i].id),
                ),
              ),
            ],

            // ---- Recent ----
            SectionHeader(
              title: 'Recent expenses',
              actionLabel: expenses.isEmpty ? null : 'See all',
              onAction: () => context.push(AppRoutes.allExpenses),
            ),
            if (expenses.isEmpty)
              EmptyState(
                icon: LucideIcons.receipt,
                title: 'No expenses yet',
                message: 'Expenses you add to your trips will appear here.',
                actionLabel: 'Add an expense',
                onAction: () => context.push(AppRoutes.addExpense),
                compact: true,
              )
            else
              for (final e in expenses.take(6))
                ExpenseTile(expense: e, showTrip: true),
          ],
        ),
      ),
    );
  }
}

class _BalanceHero extends StatelessWidget {
  const _BalanceHero({required this.summary});
  final MoneySummary summary;

  @override
  Widget build(BuildContext context) {
    final net = summary.netCents;
    return Container(
      padding: const EdgeInsets.all(18),
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(AppRadius.lg),
        gradient: const LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: [Color(0xFF134E4A), AppColors.primary],
        ),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            'Outstanding balance',
            style: context.text.labelLarge?.copyWith(color: Colors.white70),
          ),
          const SizedBox(height: 6),
          Text(
            net == 0
                ? 'All settled up 🎉'
                : '${net > 0 ? '+' : '-'}${Money.format(net.abs())}',
            style: context.text.headlineMedium?.copyWith(color: Colors.white),
          ),
          Text(
            net == 0
                ? 'Nobody owes anybody across your trips.'
                : net > 0
                ? 'Overall, friends owe you money.'
                : 'Overall, you owe your friends.',
            style: context.text.bodySmall?.copyWith(color: Colors.white70),
          ),
          const SizedBox(height: 14),
          Row(
            children: [
              _Pill(
                icon: LucideIcons.arrowDownLeft,
                label: 'You will receive',
                value: Money.format(summary.owedToMeCents),
              ),
              const SizedBox(width: 10),
              _Pill(
                icon: LucideIcons.arrowUpRight,
                label: 'You need to pay',
                value: Money.format(summary.iOweCents),
              ),
            ],
          ),
          const SizedBox(height: 10),
          Text(
            'Settled so far: ${Money.format(summary.settledCents)}'
            '${summary.pendingSettlements > 0 ? ' · ${summary.pendingSettlements} awaiting confirmation' : ''}',
            style: context.text.labelSmall?.copyWith(color: Colors.white70),
          ),
        ],
      ),
    );
  }
}

class _Pill extends StatelessWidget {
  const _Pill({required this.icon, required this.label, required this.value});
  final IconData icon;
  final String label;
  final String value;

  @override
  Widget build(BuildContext context) {
    return Expanded(
      child: Container(
        padding: const EdgeInsets.all(10),
        decoration: BoxDecoration(
          color: Colors.white.withValues(alpha: 0.12),
          borderRadius: BorderRadius.circular(AppRadius.md),
        ),
        child: Row(
          children: [
            Icon(icon, size: 18, color: Colors.white),
            const SizedBox(width: 8),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    label,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: context.text.labelSmall?.copyWith(
                      color: Colors.white70,
                    ),
                  ),
                  FittedBox(
                    fit: BoxFit.scaleDown,
                    child: Text(
                      value,
                      style: context.text.titleSmall?.copyWith(
                        color: Colors.white,
                        fontWeight: FontWeight.w800,
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _NavCard extends StatelessWidget {
  const _NavCard({
    required this.icon,
    required this.label,
    required this.onTap,
    this.badge = 0,
  });

  final IconData icon;
  final String label;
  final VoidCallback onTap;
  final int badge;

  @override
  Widget build(BuildContext context) {
    return AppCard(
      onTap: onTap,
      padding: const EdgeInsets.symmetric(vertical: 14, horizontal: 8),
      child: Column(
        children: [
          Badge(
            isLabelVisible: badge > 0,
            label: Text('$badge'),
            backgroundColor: AppColors.accent,
            child: Icon(icon, color: context.colors.primary),
          ),
          const SizedBox(height: 8),
          Text(
            label,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: context.text.labelMedium?.copyWith(
              fontWeight: FontWeight.w600,
            ),
          ),
        ],
      ),
    );
  }
}

class _TripMoneyCard extends ConsumerWidget {
  const _TripMoneyCard({required this.tripId});
  final String tripId;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final trip = ref.watch(tripByIdProvider(tripId))!;
    final spent = ref
        .watch(tripExpensesProvider(tripId))
        .fold(0, (a, e) => a + e.amountCents);
    final net = ref.watch(myTripBalanceProvider(tripId))?.netCents ?? 0;
    return SizedBox(
      width: 200,
      child: AppCard(
        onTap: () => context.push(AppRoutes.trip(tripId, tab: 'expenses')),
        padding: const EdgeInsets.all(14),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Icon(
                  trip.category.icon,
                  size: 16,
                  color: context.colors.primary,
                ),
                const SizedBox(width: 6),
                Expanded(
                  child: Text(
                    trip.title,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: context.text.titleSmall,
                  ),
                ),
              ],
            ),
            const Spacer(),
            Text(
              Money.format(spent),
              style: context.text.titleMedium?.copyWith(
                fontWeight: FontWeight.w800,
              ),
            ),
            const SizedBox(height: 2),
            Text(
              net == 0
                  ? 'Settled'
                  : net > 0
                  ? 'You get ${Money.format(net)}'
                  : 'You owe ${Money.format(-net)}',
              style: context.text.labelMedium?.copyWith(
                color: net == 0
                    ? context.palette.muted
                    : net > 0
                    ? context.palette.positive
                    : context.palette.negative,
                fontWeight: FontWeight.w600,
              ),
            ),
          ],
        ),
      ),
    );
  }
}
