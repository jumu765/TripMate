import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:material_ui/material_ui.dart';

import '../../app/routes.dart';
import '../../core/theme/app_colors.dart';
import '../../core/utils/formatters.dart';
import '../../core/widgets/states.dart';
import '../../data/models/expense.dart';
import '../../data/repositories/selectors.dart';
import 'widgets/expense_tile.dart';

enum _DateRange {
  all('Any date'),
  week('Last 7 days'),
  month('Last 30 days'),
  custom('Custom');

  const _DateRange(this.label);
  final String label;
}

/// Searchable, filterable list of expenses, grouped by day.
/// Shows one trip when [tripId] is set, otherwise all of the user's trips.
class AllExpensesScreen extends ConsumerStatefulWidget {
  const AllExpensesScreen({super.key, this.tripId});
  final String? tripId;

  @override
  ConsumerState<AllExpensesScreen> createState() => _AllExpensesScreenState();
}

class _AllExpensesScreenState extends ConsumerState<AllExpensesScreen> {
  final _search = TextEditingController();
  ExpenseCategory? _category;
  _DateRange _range = _DateRange.all;
  DateTimeRange? _custom;
  late String? _tripId = widget.tripId;
  bool _onlyMine = false;

  @override
  void dispose() {
    _search.dispose();
    super.dispose();
  }

  Future<void> _pickRange() async {
    final picked = await showDateRangePicker(
      context: context,
      firstDate: DateTime(2020),
      lastDate: Dates.today().add(const Duration(days: 365)),
      initialDateRange: _custom,
    );
    if (picked != null) {
      setState(() {
        _custom = picked;
        _range = _DateRange.custom;
      });
    }
  }

  bool _matchesDate(Expense e) {
    final today = Dates.today();
    return switch (_range) {
      _DateRange.all => true,
      _DateRange.week => !e.date.isBefore(
        today.subtract(const Duration(days: 7)),
      ),
      _DateRange.month => !e.date.isBefore(
        today.subtract(const Duration(days: 30)),
      ),
      _DateRange.custom =>
        _custom == null ||
            (!e.date.isBefore(_custom!.start) &&
                e.date.isBefore(_custom!.end.add(const Duration(days: 1)))),
    };
  }

  @override
  Widget build(BuildContext context) {
    final me = ref.watch(currentUserIdProvider);
    final trips = ref.watch(myTripsProvider);
    final source = _tripId == null
        ? ref.watch(myExpensesProvider)
        : ref.watch(tripExpensesProvider(_tripId!));
    final q = _search.text.trim().toLowerCase();
    final list = source.where((e) {
      if (q.isNotEmpty &&
          !e.title.toLowerCase().contains(q) &&
          !e.notes.toLowerCase().contains(q)) {
        return false;
      }
      if (_category != null && e.category != _category) return false;
      if (_onlyMine && e.paidBy != me && !e.shares.containsKey(me)) {
        return false;
      }
      return _matchesDate(e);
    }).toList();
    final total = list.fold(0, (a, e) => a + e.amountCents);

    // Group by calendar day.
    final groups = <DateTime, List<Expense>>{};
    for (final e in list) {
      groups.putIfAbsent(Dates.dateOnly(e.date), () => []).add(e);
    }
    final days = groups.keys.toList()..sort((a, b) => b.compareTo(a));
    final tripTitle = _tripId == null
        ? null
        : ref.watch(tripByIdProvider(_tripId!))?.title;

    return Scaffold(
      appBar: AppBar(
        title: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            const Text('Expenses'),
            Text(
              tripTitle ?? 'All your trips',
              style: context.text.labelMedium?.copyWith(
                color: context.palette.muted,
              ),
            ),
          ],
        ),
      ),
      floatingActionButton: FloatingActionButton(
        heroTag: 'all-expenses-fab',
        tooltip: 'Add expense',
        onPressed: () => context.push(
          _tripId == null
              ? AppRoutes.addExpense
              : AppRoutes.addExpenseFor(_tripId!),
        ),
        child: const Icon(LucideIcons.plus),
      ),
      body: Column(
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(20, 4, 20, 8),
            child: TextField(
              controller: _search,
              onChanged: (_) => setState(() {}),
              decoration: InputDecoration(
                hintText: 'Search expenses',
                prefixIcon: const Icon(LucideIcons.search, size: 20),
                suffixIcon: _search.text.isEmpty
                    ? null
                    : IconButton(
                        tooltip: 'Clear search',
                        icon: const Icon(LucideIcons.x, size: 18),
                        onPressed: () => setState(_search.clear),
                      ),
              ),
            ),
          ),
          SizedBox(
            height: 44,
            child: ListView(
              scrollDirection: Axis.horizontal,
              padding: const EdgeInsets.symmetric(horizontal: 20),
              children: [
                if (widget.tripId == null) ...[
                  _MenuChip<String?>(
                    icon: LucideIcons.map,
                    label: _tripId == null
                        ? 'All trips'
                        : (tripTitle ?? 'Trip'),
                    active: _tripId != null,
                    options: [
                      (null, 'All trips'),
                      for (final t in trips) (t.id, t.title),
                    ],
                    onSelected: (v) => setState(() => _tripId = v),
                  ),
                  const SizedBox(width: 8),
                ],
                _MenuChip<_DateRange>(
                  icon: LucideIcons.calendarDays,
                  label: _range == _DateRange.custom && _custom != null
                      ? Dates.range(_custom!.start, _custom!.end)
                      : _range.label,
                  active: _range != _DateRange.all,
                  options: [for (final r in _DateRange.values) (r, r.label)],
                  onSelected: (r) {
                    if (r == _DateRange.custom) {
                      _pickRange();
                    } else {
                      setState(() => _range = r);
                    }
                  },
                ),
                const SizedBox(width: 8),
                _MenuChip<ExpenseCategory?>(
                  icon: LucideIcons.tag,
                  label: _category?.label ?? 'All categories',
                  active: _category != null,
                  options: [
                    (null, 'All categories'),
                    for (final c in ExpenseCategory.values) (c, c.label),
                  ],
                  onSelected: (c) => setState(() => _category = c),
                ),
                const SizedBox(width: 8),
                FilterChip(
                  label: const Text('Involving me'),
                  selected: _onlyMine,
                  onSelected: (v) => setState(() => _onlyMine = v),
                ),
              ],
            ),
          ),
          Padding(
            padding: const EdgeInsets.fromLTRB(20, 10, 20, 4),
            child: Row(
              children: [
                Text(
                  '${list.length} expense${list.length == 1 ? '' : 's'}',
                  style: context.text.labelLarge?.copyWith(
                    color: context.palette.muted,
                  ),
                ),
                const Spacer(),
                Text(
                  'Total ${Money.format(total)}',
                  style: context.text.labelLarge?.copyWith(
                    fontWeight: FontWeight.w800,
                  ),
                ),
              ],
            ),
          ),
          Expanded(
            child: list.isEmpty
                ? SingleChildScrollView(
                    child: EmptyState(
                      icon: LucideIcons.searchX,
                      title: 'No expenses found',
                      message: 'Try changing the search or filters.',
                      actionLabel: 'Reset filters',
                      onAction: () => setState(() {
                        _search.clear();
                        _category = null;
                        _range = _DateRange.all;
                        _onlyMine = false;
                        _tripId = widget.tripId;
                      }),
                    ),
                  )
                : ListView.builder(
                    padding: const EdgeInsets.only(bottom: 96),
                    itemCount: days.length,
                    itemBuilder: (context, i) {
                      final day = days[i];
                      final items = groups[day]!;
                      final dayTotal = items.fold(
                        0,
                        (a, e) => a + e.amountCents,
                      );
                      return Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Padding(
                            padding: const EdgeInsets.fromLTRB(20, 14, 20, 4),
                            child: Row(
                              children: [
                                Text(
                                  Dates.weekday(day),
                                  style: context.text.labelLarge,
                                ),
                                const Spacer(),
                                Text(
                                  Money.format(dayTotal),
                                  style: context.text.labelMedium?.copyWith(
                                    color: context.palette.muted,
                                  ),
                                ),
                              ],
                            ),
                          ),
                          for (final e in items)
                            ExpenseTile(expense: e, showTrip: _tripId == null),
                        ],
                      );
                    },
                  ),
          ),
        ],
      ),
    );
  }
}

/// Chip that opens a menu of options.
class _MenuChip<T> extends StatelessWidget {
  const _MenuChip({
    required this.icon,
    required this.label,
    required this.active,
    required this.options,
    required this.onSelected,
  });

  final IconData icon;
  final String label;
  final bool active;
  final List<(T, String)> options;
  final ValueChanged<T> onSelected;

  @override
  Widget build(BuildContext context) {
    return MenuAnchor(
      menuChildren: [
        for (final (value, text) in options)
          MenuItemButton(onPressed: () => onSelected(value), child: Text(text)),
      ],
      builder: (context, controller, _) => InputChip(
        avatar: Icon(icon, size: 16),
        label: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 160),
          child: Text(label, overflow: TextOverflow.ellipsis),
        ),
        selected: active,
        showCheckmark: false,
        deleteIcon: const Icon(LucideIcons.chevronDown, size: 16),
        onDeleted: () =>
            controller.isOpen ? controller.close() : controller.open(),
        onPressed: () =>
            controller.isOpen ? controller.close() : controller.open(),
      ),
    );
  }
}
