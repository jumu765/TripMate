import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:material_ui/material_ui.dart';

import '../../../app/routes.dart';
import '../../../core/logic/budget_calculator.dart';
import '../../../core/theme/app_colors.dart';
import '../../../core/theme/app_theme.dart';
import '../../../core/utils/formatters.dart';
import '../../../core/widgets/badges.dart';
import '../../../core/widgets/common.dart';
import '../../../core/widgets/visuals.dart';
import '../../../data/models/booking.dart';
import '../../../data/models/expense.dart';
import '../../../data/models/trip.dart';
import '../../../data/models/trip_member.dart';
import '../../../data/repositories/repositories.dart';
import '../../../data/repositories/selectors.dart';
import '../../expenses/widgets/expense_tile.dart';
import '../../notifications/widgets/notification_tile.dart';
import '../trip_workspace_screen.dart';
import '../widgets/workspace_tab.dart';

class OverviewTab extends ConsumerWidget {
  const OverviewTab({
    super.key,
    required this.trip,
    required this.role,
    required this.onNavigate,
  });

  final Trip trip;
  final TripRole role;
  final ValueChanged<WorkspaceSection> onNavigate;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final members = ref.watch(activeMembersProvider(trip.id));
    final expenses = ref.watch(tripExpensesProvider(trip.id));
    final itinerary = ref.watch(tripItineraryProvider(trip.id));
    final myBalance = ref.watch(myTripBalanceProvider(trip.id));
    final pendingRequests = ref
        .watch(tripMembershipsProvider(trip.id))
        .where((m) => m.status == MembershipStatus.requested)
        .length;
    final activity = ref
        .watch(notificationsProvider)
        .where((n) => n.tripId == trip.id)
        .take(3)
        .toList();

    final budget = BudgetSummary.of(trip.budgetCents, expenses);
    final spent = budget.spentCents;
    final now = DateTime.now();
    final upcoming = itinerary.where((i) => i.startsAt.isAfter(now)).take(3);
    final byCategory = <ExpenseCategory, int>{};
    for (final e in expenses) {
      byCategory[e.category] = (byCategory[e.category] ?? 0) + e.amountCents;
    }
    final topCategories = byCategory.entries.toList()
      ..sort((a, b) => b.value.compareTo(a.value));

    final net = myBalance?.netCents ?? 0;

    return WorkspaceTab(
      storageKey: 'overview',
      slivers: [
        SliverPadding(
          padding: const EdgeInsets.fromLTRB(20, 16, 20, 0),
          sliver: SliverList.list(
            children: [
              if (role.canManageMembers && pendingRequests > 0) ...[
                AppCard(
                  color: context.palette.warningContainer,
                  borderColor: Colors.transparent,
                  padding: const EdgeInsets.all(12),
                  onTap: () => context.push(AppRoutes.joinRequests(trip.id)),
                  child: Row(
                    children: [
                      Icon(
                        LucideIcons.userPlus,
                        color: context.palette.warning,
                      ),
                      const SizedBox(width: 10),
                      Expanded(
                        child: Text(
                          '$pendingRequests join request${pendingRequests == 1 ? '' : 's'} waiting for approval',
                          style: context.text.titleSmall?.copyWith(
                            color: context.palette.warning,
                          ),
                        ),
                      ),
                      Icon(
                        LucideIcons.chevronRight,
                        size: 18,
                        color: context.palette.warning,
                      ),
                    ],
                  ),
                ),
                const SizedBox(height: 14),
              ],
              // ---- Key numbers ----
              Row(
                children: [
                  Expanded(
                    child: StatTile(
                      label: 'Members',
                      value: '${members.length}',
                      icon: LucideIcons.users,
                      caption: 'of ${trip.maxMembers} max',
                    ),
                  ),
                  const SizedBox(width: 10),
                  Expanded(
                    child: StatTile(
                      label: 'Activities',
                      value: '${itinerary.length}',
                      icon: LucideIcons.calendarDays,
                      color: const Color(0xFF6366F1),
                      caption: '${trip.durationDays} days',
                    ),
                  ),
                  const SizedBox(width: 10),
                  Expanded(
                    child: StatTile(
                      label: 'Expenses',
                      value: '${expenses.length}',
                      icon: LucideIcons.receipt,
                      color: AppColors.accent,
                      caption: Money.compact(spent),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 14),

              // ---- My position ----
              AppCard(
                onTap: () => onNavigate(WorkspaceSection.settlements),
                child: Row(
                  children: [
                    IconBox(
                      icon: net >= 0
                          ? LucideIcons.arrowDownLeft
                          : LucideIcons.arrowUpRight,
                      color: net == 0
                          ? context.palette.muted
                          : net > 0
                          ? context.palette.positive
                          : context.palette.negative,
                    ),
                    const SizedBox(width: 12),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            net == 0
                                ? "You're all settled"
                                : net > 0
                                ? 'You will receive'
                                : 'You need to pay',
                            style: context.text.labelMedium?.copyWith(
                              color: context.palette.muted,
                            ),
                          ),
                          AmountText(
                            net.abs(),
                            signed: false,
                            neutral: net == 0,
                            style: context.text.titleLarge,
                          ),
                        ],
                      ),
                    ),
                    TextButton(
                      onPressed: () => onNavigate(WorkspaceSection.settlements),
                      child: const Text('Details'),
                    ),
                  ],
                ),
              ),
              const SizedBox(height: 14),

              // ---- Budget ----
              AppCard(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      children: [
                        Text('Budget', style: context.text.titleMedium),
                        const Spacer(),
                        TextButton(
                          onPressed: () =>
                              context.push(AppRoutes.tripReport(trip.id)),
                          child: const Text('Full report'),
                        ),
                      ],
                    ),
                    Text.rich(
                      TextSpan(
                        children: [
                          TextSpan(
                            text: Money.format(spent),
                            style: context.text.headlineSmall,
                          ),
                          TextSpan(
                            text: trip.budgetCents > 0
                                ? '  of ${Money.format(trip.budgetCents)}'
                                : '  spent (no budget set)',
                            style: context.text.bodyMedium?.copyWith(
                              color: context.palette.muted,
                            ),
                          ),
                        ],
                      ),
                    ),
                    if (budget.hasBudget) ...[
                      const SizedBox(height: 10),
                      ProgressBar(value: budget.usedFraction, height: 10),
                      const SizedBox(height: 6),
                      Text(
                        budget.isOver
                            ? 'Over budget by ${Money.format(budget.overByCents)}'
                            : '${Money.format(budget.remainingCents)} left '
                                  '· ${budget.usedPercent}% used',
                        style: context.text.labelMedium?.copyWith(
                          color: budget.isOver
                              ? context.palette.negative
                              : context.palette.muted,
                        ),
                      ),
                    ],
                    if (topCategories.isNotEmpty) ...[
                      const SizedBox(height: 14),
                      for (final entry in topCategories.take(3))
                        Padding(
                          padding: const EdgeInsets.only(bottom: 8),
                          child: Row(
                            children: [
                              Icon(
                                entry.key.visual.icon,
                                size: 16,
                                color: entry.key.visual.color,
                              ),
                              const SizedBox(width: 8),
                              Expanded(
                                child: Text(
                                  entry.key.label,
                                  style: context.text.bodyMedium,
                                ),
                              ),
                              Text(
                                Money.format(entry.value),
                                style: context.text.labelLarge,
                              ),
                            ],
                          ),
                        ),
                    ],
                  ],
                ),
              ),
            ],
          ),
        ),

        // ---- Quick actions ----
        const SliverToBoxAdapter(child: SectionHeader(title: 'Quick actions')),
        SliverToBoxAdapter(
          child: SizedBox(
            height: 92,
            child: ListView(
              scrollDirection: Axis.horizontal,
              padding: AppSpacing.screen,
              children: [
                _QuickAction(
                  icon: LucideIcons.receipt,
                  label: 'Add expense',
                  color: AppColors.accent,
                  onTap: () => context.push(AppRoutes.addExpenseFor(trip.id)),
                ),
                _QuickAction(
                  icon: LucideIcons.calendarPlus,
                  label: 'Add activity',
                  color: const Color(0xFF6366F1),
                  onTap: () => context.push(AppRoutes.addActivity(trip.id)),
                ),
                if (role.canManageMembers)
                  _QuickAction(
                    icon: LucideIcons.userPlus,
                    label: 'Invite',
                    color: const Color(0xFF0EA5E9),
                    onTap: () => context.push(AppRoutes.inviteMember(trip.id)),
                  ),
                _QuickAction(
                  icon: LucideIcons.handCoins,
                  label: 'Settle up',
                  color: context.palette.positive,
                  onTap: () =>
                      context.push(AppRoutes.recordSettlement(trip.id)),
                ),
                _QuickAction(
                  icon: LucideIcons.chartPie,
                  label: 'Report',
                  color: AppColors.primary,
                  onTap: () => context.push(AppRoutes.tripReport(trip.id)),
                ),
              ],
            ),
          ),
        ),

        // ---- Tour access & bookings (owner/admins) ----
        if (role.canManageMembers) ...[
          const SliverToBoxAdapter(
            child: SectionHeader(title: 'Tour access & bookings'),
          ),
          SliverPadding(
            padding: const EdgeInsets.symmetric(horizontal: 20),
            sliver: SliverToBoxAdapter(child: _TourAccessCard(trip: trip)),
          ),
        ],

        // ---- Up next ----
        SliverToBoxAdapter(
          child: SectionHeader(
            title: 'Up next',
            actionLabel: 'Full itinerary',
            onAction: () => onNavigate(WorkspaceSection.itinerary),
          ),
        ),
        SliverPadding(
          padding: AppSpacing.screen,
          sliver: SliverToBoxAdapter(
            child: upcoming.isEmpty
                ? AppCard(
                    child: Text(
                      itinerary.isEmpty
                          ? 'No activities planned yet.'
                          : 'Nothing else scheduled for this trip.',
                      style: context.text.bodyMedium?.copyWith(
                        color: context.palette.muted,
                      ),
                    ),
                  )
                : AppCard(
                    padding: const EdgeInsets.symmetric(vertical: 6),
                    child: Column(
                      children: [
                        for (final item in upcoming)
                          ListTile(
                            leading: IconBox(
                              icon: item.type.visual.icon,
                              color: item.type.visual.color,
                              size: 40,
                            ),
                            title: Text(
                              item.title,
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: context.text.titleSmall,
                            ),
                            subtitle: Text(
                              '${Dates.weekday(item.startsAt)} · ${Dates.time(item.startsAt)} · ${item.location}',
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: context.text.bodySmall,
                            ),
                            onTap: () => context.push(
                              AppRoutes.activity(trip.id, item.id),
                            ),
                          ),
                      ],
                    ),
                  ),
          ),
        ),

        // ---- Recent expenses ----
        SliverToBoxAdapter(
          child: SectionHeader(
            title: 'Recent expenses',
            actionLabel: expenses.isEmpty ? null : 'See all',
            onAction: () => onNavigate(WorkspaceSection.expenses),
          ),
        ),
        if (expenses.isEmpty)
          SliverPadding(
            padding: AppSpacing.screen,
            sliver: SliverToBoxAdapter(
              child: AppCard(
                child: Text(
                  'No expenses yet. Add the first one to start tracking.',
                  style: context.text.bodyMedium?.copyWith(
                    color: context.palette.muted,
                  ),
                ),
              ),
            ),
          )
        else
          SliverList.list(
            children: [
              for (final e in expenses.take(3)) ExpenseTile(expense: e),
            ],
          ),

        // ---- About ----
        if (trip.description.isNotEmpty) ...[
          const SliverToBoxAdapter(child: SectionHeader(title: 'About')),
          SliverPadding(
            padding: AppSpacing.screen,
            sliver: SliverToBoxAdapter(
              child: Text(
                trip.description,
                style: context.text.bodyMedium?.copyWith(height: 1.55),
              ),
            ),
          ),
        ],

        // ---- Activity ----
        if (activity.isNotEmpty) ...[
          const SliverToBoxAdapter(
            child: SectionHeader(title: 'Recent activity'),
          ),
          SliverList.list(
            children: [
              for (final n in activity)
                NotificationTile(notification: n, dense: true),
            ],
          ),
        ],
      ],
    );
  }
}

class _QuickAction extends StatelessWidget {
  const _QuickAction({
    required this.icon,
    required this.label,
    required this.color,
    required this.onTap,
  });

  final IconData icon;
  final String label;
  final Color color;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.only(right: 10),
      child: SizedBox(
        width: 82,
        child: InkWell(
          onTap: onTap,
          borderRadius: BorderRadius.circular(AppRadius.md),
          child: Column(
            children: [
              IconBox(icon: icon, color: color, size: 52),
              const SizedBox(height: 8),
              Text(
                label,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: context.text.labelMedium,
              ),
            ],
          ),
        ),
      ),
    );
  }
}

/// Owner/admins: the tour's visibility, who can see it (Custom) and its
/// booking requests.
class _TourAccessCard extends ConsumerWidget {
  const _TourAccessCard({required this.trip});
  final Trip trip;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final bookings = ref.watch(tripBookingsProvider(trip.id));
    final pending = bookings
        .where((b) => b.status == BookingStatus.pending)
        .length;
    final audience = ref.watch(tripAudienceProvider(trip.id)).length;
    return AppCard(
      key: const Key('tour-access-card'),
      padding: const EdgeInsets.symmetric(vertical: 4),
      child: Column(
        children: [
          ListTile(
            key: const Key('tour-bookings-link'),
            leading: const Icon(LucideIcons.ticket),
            title: const Text('Booking requests'),
            subtitle: Text(
              bookings.isEmpty
                  ? 'No bookings yet'
                  : '$pending pending · ${bookings.length} in total',
            ),
            trailing: pending > 0
                ? Badge(label: Text('$pending'))
                : const Icon(LucideIcons.chevronRight, size: 18),
            onTap: () => context.push(AppRoutes.tripBookings(trip.id)),
          ),
          ListTile(
            key: const Key('tour-audience-link'),
            leading: Icon(trip.visibility.icon),
            title: Row(
              children: [
                const Flexible(child: Text('Who can see it')),
                const SizedBox(width: 8),
                TripVisibilityBadge(trip.visibility),
              ],
            ),
            subtitle: Text(
              trip.visibility == TripVisibility.custom
                  ? '$audience selected ${audience == 1 ? 'person' : 'people'}'
                        ' and members'
                  : trip.visibility.description,
              maxLines: 2,
              overflow: TextOverflow.ellipsis,
            ),
            trailing: const Icon(LucideIcons.chevronRight, size: 18),
            onTap: () => context.push(AppRoutes.tripAudience(trip.id)),
          ),
        ],
      ),
    );
  }
}
