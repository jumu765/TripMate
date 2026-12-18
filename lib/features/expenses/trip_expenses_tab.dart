import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:material_ui/material_ui.dart';

import '../../app/routes.dart';
import '../../core/theme/app_colors.dart';
import '../../core/utils/formatters.dart';
import '../../core/widgets/common.dart';
import '../../core/widgets/states.dart';
import '../../core/widgets/visuals.dart';
import '../../data/models/expense.dart';
import '../../data/models/trip.dart';
import '../../data/models/trip_member.dart';
import '../../data/repositories/selectors.dart';
import '../trips/widgets/workspace_tab.dart';
import 'widgets/expense_tile.dart';

class TripExpensesTab extends ConsumerStatefulWidget {
  const TripExpensesTab({super.key, required this.trip, required this.role});

  final Trip trip;
  final TripRole role;

  @override
  ConsumerState<TripExpensesTab> createState() => _TripExpensesTabState();
}

class _TripExpensesTabState extends ConsumerState<TripExpensesTab> {
  ExpenseCategory? _category;

  @override
  Widget build(BuildContext context) {
    final trip = widget.trip;
    final me = ref.watch(currentUserIdProvider);
    final all = ref.watch(tripExpensesProvider(trip.id));
    final list = _category == null
        ? all
        : all.where((e) => e.category == _category).toList();
    final total = all.fold(0, (a, e) => a + e.amountCents);
    final myPaid = all
        .where((e) => e.paidBy == me)
        .fold(0, (a, e) => a + e.amountCents);
    final myShare = all.fold(0, (a, e) => a + e.shareOf(me));
    final filteredTotal = list.fold(0, (a, e) => a + e.amountCents);
    final usedCategories = ExpenseCategory.values
        .where((c) => all.any((e) => e.category == c))
        .toList();

    return WorkspaceTab(
      storageKey: 'expenses',
      slivers: [
        SliverPadding(
          padding: const EdgeInsets.fromLTRB(20, 16, 20, 0),
          sliver: SliverToBoxAdapter(
            child: Row(
              children: [
                Expanded(
                  child: StatTile(
                    label: 'Group total',
                    value: Money.format(total),
                    icon: LucideIcons.receipt,
                    caption: '${all.length} expenses',
                  ),
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: StatTile(
                    label: 'You paid',
                    value: Money.format(myPaid),
                    icon: LucideIcons.wallet,
                    color: AppColors.accent,
                    caption: 'Your share ${Money.format(myShare)}',
                  ),
                ),
              ],
            ),
          ),
        ),
        SliverToBoxAdapter(
          child: Padding(
            padding: const EdgeInsets.fromLTRB(20, 12, 20, 0),
            child: Row(
              children: [
                Expanded(
                  child: OutlinedButton.icon(
                    style: OutlinedButton.styleFrom(
                      minimumSize: const Size(0, 44),
                    ),
                    onPressed: () =>
                        context.push(AppRoutes.tripExpenses(trip.id)),
                    icon: const Icon(LucideIcons.listFilter, size: 16),
                    label: const Text('Search & filter'),
                  ),
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: OutlinedButton.icon(
                    style: OutlinedButton.styleFrom(
                      minimumSize: const Size(0, 44),
                    ),
                    onPressed: () =>
                        context.push(AppRoutes.tripReport(trip.id)),
                    icon: const Icon(LucideIcons.chartPie, size: 16),
                    label: const Text('Analytics'),
                  ),
                ),
              ],
            ),
          ),
        ),
        if (usedCategories.length > 1) ...[
          const SliverToBoxAdapter(child: SizedBox(height: 12)),
          SliverToBoxAdapter(
            child: FilterChipsRow<ExpenseCategory?>(
              options: [null, ...usedCategories],
              selected: _category,
              labelOf: (c) => c?.label ?? 'All',
              iconOf: (c) => c?.visual.icon,
              onSelected: (c) => setState(() => _category = c),
            ),
          ),
        ],
        SliverToBoxAdapter(
          child: SectionHeader(
            title: _category == null
                ? 'All expenses'
                : '${_category!.label} · ${Money.format(filteredTotal)}',
          ),
        ),
        if (list.isEmpty)
          SliverToBoxAdapter(
            child: EmptyState(
              icon: LucideIcons.receipt,
              title: all.isEmpty
                  ? 'No expenses yet'
                  : 'Nothing in this category',
              message: all.isEmpty
                  ? 'Record what the group spends and TripMate will work out '
                        'who owes whom.'
                  : 'Try another category.',
              actionLabel: all.isEmpty ? 'Add an expense' : null,
              onAction: () => context.push(AppRoutes.addExpenseFor(trip.id)),
              compact: true,
            ),
          )
        else
          SliverList.builder(
            itemCount: list.length,
            itemBuilder: (_, i) => ExpenseTile(expense: list[i]),
          ),
      ],
    );
  }
}
