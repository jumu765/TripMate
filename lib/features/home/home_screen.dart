import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:material_ui/material_ui.dart';

import '../../app/routes.dart';
import '../../core/logic/budget_calculator.dart';
import '../../core/theme/app_colors.dart';
import '../../core/theme/app_theme.dart';
import '../../core/utils/formatters.dart';
import '../../core/widgets/common.dart';
import '../../core/widgets/states.dart';
import '../../core/widgets/trip_cover.dart';
import '../../core/widgets/brand.dart';
import '../../core/widgets/visuals.dart';
import '../../data/featured_destinations.dart';
import '../../data/models/itinerary_item.dart';
import '../../data/models/settlement.dart';
import '../../data/models/trip.dart';
import '../../data/backend/backend.dart';
import '../../data/repositories/repositories.dart';
import '../../data/repositories/selectors.dart';
import '../expenses/widgets/expense_tile.dart';
import '../notifications/widgets/notification_tile.dart';
import '../destinations/widgets/destination_hero_carousel.dart';
import '../auth/guest_gate.dart';
import '../explore_bd/widgets/explore_home_section.dart';
import '../trips/widgets/trip_card.dart';

class HomeScreen extends ConsumerWidget {
  const HomeScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final trips = ref.watch(myTripsProvider).where((t) => !t.isArchived);
    final ongoing = trips.where((t) => t.status == TripStatus.ongoing).toList();
    final upcoming = trips
        .where((t) => t.status == TripStatus.upcoming)
        .toList();
    final unread = ref.watch(unreadNotificationCountProvider);
    // Guests (not signed in) see the same banner and Explore sections, the
    // public tours, and Log in / Sign up instead of personal sections.
    final guest = ref.watch(isGuestProvider);

    return Scaffold(
      body: SafeArea(
        bottom: false,
        child: RefreshIndicator(
          onRefresh: () => ref.read(backendProvider).refresh(),
          child: CustomScrollView(
            slivers: [
              SliverToBoxAdapter(
                child: Padding(
                  padding: const EdgeInsets.fromLTRB(20, 12, 12, 0),
                  child: guest
                      ? const GuestHeader()
                      : Row(
                          key: const Key('home-brand-header'),
                          children: [
                            const Expanded(child: TripMateBrandHeader()),
                            const SizedBox(width: 8),
                            IconButton(
                              tooltip: 'Notifications',
                              onPressed: () =>
                                  context.push(AppRoutes.notifications),
                              icon: Badge(
                                isLabelVisible: unread > 0,
                                label: Text('$unread'),
                                backgroundColor: AppColors.accent,
                                child: const Icon(LucideIcons.bell),
                              ),
                            ),
                          ],
                        ),
                ),
              ),
              // Featured destinations: the first section under the top bar.
              SliverToBoxAdapter(
                child: Padding(
                  padding: const EdgeInsets.only(top: 16),
                  child: DestinationHeroCarousel(
                    destinations: featuredDestinations,
                    onExplore: (d) => context.push(AppRoutes.destination(d.id)),
                  ),
                ),
              ),
              // Explore Bangladesh: a separate section below the banner.
              const SliverToBoxAdapter(child: ExploreBangladeshHomeSection()),
              SliverToBoxAdapter(
                child: Padding(
                  padding: const EdgeInsets.fromLTRB(20, 16, 20, 0),
                  child: _SearchShortcut(
                    onTap: () => context.go(AppRoutes.explore),
                  ),
                ),
              ),
              if (guest) ...[
                const SliverToBoxAdapter(child: _GuestTours()),
                const SliverToBoxAdapter(child: _GuestWelcome()),
              ] else if (trips.isEmpty)
                SliverToBoxAdapter(
                  child: EmptyState(
                    icon: LucideIcons.map,
                    title: 'No trips yet',
                    message:
                        'Create your first trip or explore public trips to '
                        'join with others.',
                    actionLabel: 'Create a trip',
                    onAction: () => context.push(AppRoutes.createTrip),
                  ),
                )
              else ...[
                if (ongoing.isNotEmpty)
                  SliverToBoxAdapter(
                    child: Padding(
                      padding: const EdgeInsets.fromLTRB(20, 20, 20, 0),
                      child: _ActiveTripCard(trip: ongoing.first),
                    ),
                  )
                else if (upcoming.isNotEmpty)
                  SliverToBoxAdapter(
                    child: Padding(
                      padding: const EdgeInsets.fromLTRB(20, 20, 20, 0),
                      child: _ActiveTripCard(trip: upcoming.first),
                    ),
                  ),
              ],
              if (!guest) ...[
                const SliverToBoxAdapter(child: _QuickActions()),
                const SliverToBoxAdapter(child: _PendingActions()),
                const SliverToBoxAdapter(child: _MoneySummaryCard()),
              ],
              if (!guest && upcoming.isNotEmpty) ...[
                SliverToBoxAdapter(
                  child: SectionHeader(
                    title: 'Upcoming trips',
                    actionLabel: 'See all',
                    onAction: () => context.go(AppRoutes.trips),
                  ),
                ),
                SliverToBoxAdapter(
                  child: SizedBox(
                    height: 228,
                    child: ListView.separated(
                      padding: AppSpacing.screen,
                      scrollDirection: Axis.horizontal,
                      itemCount: upcoming.length,
                      separatorBuilder: (_, _) => const SizedBox(width: 12),
                      itemBuilder: (context, i) => TripMiniCard(
                        trip: upcoming[i],
                        onTap: () =>
                            context.push(AppRoutes.trip(upcoming[i].id)),
                      ),
                    ),
                  ),
                ),
              ],
              if (!guest) ...[
                const SliverToBoxAdapter(child: _UpcomingItinerary()),
                const SliverToBoxAdapter(child: _RecentExpenses()),
                const SliverToBoxAdapter(child: _RecentActivity()),
              ],
              const SliverToBoxAdapter(child: SizedBox(height: 32)),
            ],
          ),
        ),
      ),
    );
  }
}

class _SearchShortcut extends StatelessWidget {
  const _SearchShortcut({required this.onTap});
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return Material(
      color: context.colors.surface,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(AppRadius.md),
        side: BorderSide(color: context.colors.outlineVariant),
      ),
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(AppRadius.md),
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
          child: Row(
            children: [
              Icon(LucideIcons.search, size: 20, color: context.palette.muted),
              const SizedBox(width: 12),
              Expanded(
                child: Text(
                  'Search destinations or trips',
                  style: context.text.bodyLarge?.copyWith(
                    color: context.palette.muted,
                  ),
                ),
              ),
              Icon(
                LucideIcons.slidersHorizontal,
                size: 18,
                color: context.palette.muted,
              ),
            ],
          ),
        ),
      ),
    );
  }
}

/// Hero card for the ongoing (or next) trip.
class _ActiveTripCard extends ConsumerWidget {
  const _ActiveTripCard({required this.trip});
  final Trip trip;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final isOngoing = trip.status == TripStatus.ongoing;
    final day = trip.dayNumberOf(DateTime.now());
    final now = DateTime.now();
    final next = ref
        .watch(tripItineraryProvider(trip.id))
        .where((i) => i.startsAt.isAfter(now))
        .firstOrNull;
    final budget = BudgetSummary.of(
      trip.budgetCents,
      ref.watch(tripExpensesProvider(trip.id)),
    );
    final spent = budget.spentCents;

    return Card(
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        onTap: () => context.push(AppRoutes.trip(trip.id)),
        child: Column(
          children: [
            TripCover(
              trip: trip,
              height: 170,
              child: Padding(
                padding: const EdgeInsets.all(16),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      children: [
                        Flexible(
                          child: Container(
                            padding: const EdgeInsets.symmetric(
                              horizontal: 10,
                              vertical: 5,
                            ),
                            decoration: BoxDecoration(
                              color: isOngoing
                                  ? AppColors.accent
                                  : Colors.black.withValues(alpha: 0.35),
                              borderRadius: BorderRadius.circular(
                                AppRadius.pill,
                              ),
                            ),
                            child: Row(
                              mainAxisSize: MainAxisSize.min,
                              children: [
                                Icon(
                                  isOngoing
                                      ? LucideIcons.navigation
                                      : LucideIcons.clock,
                                  size: 13,
                                  color: Colors.white,
                                ),
                                const SizedBox(width: 5),
                                Flexible(
                                  child: Text(
                                    isOngoing
                                        ? 'Happening now · Day $day of ${trip.durationDays}'
                                        : 'Next trip · ${Dates.countdown(trip.startDate)}',
                                    maxLines: 1,
                                    overflow: TextOverflow.ellipsis,
                                    style: context.text.labelSmall?.copyWith(
                                      color: Colors.white,
                                      fontWeight: FontWeight.w700,
                                    ),
                                  ),
                                ),
                              ],
                            ),
                          ),
                        ),
                      ],
                    ),
                    const Spacer(),
                    Text(
                      trip.title,
                      style: context.text.headlineSmall?.copyWith(
                        color: Colors.white,
                      ),
                    ),
                    const SizedBox(height: 4),
                    Row(
                      children: [
                        const Icon(
                          LucideIcons.mapPin,
                          size: 14,
                          color: Colors.white70,
                        ),
                        const SizedBox(width: 4),
                        Expanded(
                          child: Text(
                            '${trip.destination} · ${Dates.range(trip.startDate, trip.endDate)}',
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: context.text.bodySmall?.copyWith(
                              color: Colors.white70,
                            ),
                          ),
                        ),
                      ],
                    ),
                  ],
                ),
              ),
            ),
            if (next != null)
              ListTile(
                contentPadding: const EdgeInsets.symmetric(horizontal: 16),
                leading: IconBox(
                  icon: next.type.visual.icon,
                  color: next.type.visual.color,
                  size: 40,
                ),
                title: Text(
                  next.title,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: context.text.titleSmall,
                ),
                subtitle: Text(
                  'Up next · ${Dates.weekday(next.startsAt)}, ${Dates.time(next.startsAt)}',
                  style: context.text.bodySmall,
                ),
                trailing: const Icon(LucideIcons.chevronRight, size: 18),
                onTap: () => context.push(AppRoutes.activity(trip.id, next.id)),
              ),
            const Divider(height: 1),
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 12, 16, 14),
              child: Row(
                children: [
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          budget.hasBudget
                              ? 'Spent ${Money.format(spent)} of ${Money.format(trip.budgetCents)}'
                              : 'Spent ${Money.format(spent)} · no budget set',
                          style: context.text.labelMedium,
                        ),
                        const SizedBox(height: 6),
                        ProgressBar(value: budget.usedFraction),
                      ],
                    ),
                  ),
                  const SizedBox(width: 16),
                  FilledButton.tonalIcon(
                    style: FilledButton.styleFrom(
                      minimumSize: const Size(0, 40),
                      padding: const EdgeInsets.symmetric(horizontal: 14),
                    ),
                    onPressed: () =>
                        context.push(AppRoutes.addExpenseFor(trip.id)),
                    icon: const Icon(LucideIcons.plus, size: 16),
                    label: const Text('Expense'),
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

class _QuickActions extends StatelessWidget {
  const _QuickActions();

  @override
  Widget build(BuildContext context) {
    final actions = [
      (
        LucideIcons.plus,
        'New trip',
        AppColors.primary,
        () => context.push(AppRoutes.createTrip),
      ),
      (
        LucideIcons.compass,
        'Explore',
        const Color(0xFF6366F1),
        () => context.go(AppRoutes.explore),
      ),
      (
        LucideIcons.receipt,
        'Add expense',
        AppColors.accent,
        () => context.push(AppRoutes.addExpense),
      ),
      (
        LucideIcons.handCoins,
        'Settle up',
        const Color(0xFF16A34A),
        () => context.push(AppRoutes.balances),
      ),
    ];
    return Padding(
      padding: const EdgeInsets.fromLTRB(20, 20, 20, 0),
      child: Row(
        children: [
          for (final (icon, label, color, onTap) in actions)
            Expanded(
              child: InkWell(
                onTap: onTap,
                borderRadius: BorderRadius.circular(AppRadius.md),
                child: Padding(
                  padding: const EdgeInsets.symmetric(vertical: 6),
                  child: Column(
                    children: [
                      IconBox(icon: icon, color: color, size: 54),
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
                ),
              ),
            ),
        ],
      ),
    );
  }
}

/// Things waiting for the user: invitations, requests, confirmations.
class _PendingActions extends ConsumerWidget {
  const _PendingActions();

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final me = ref.watch(currentUserIdProvider);
    final invites = ref.watch(myInvitationsProvider);
    final requests = ref.watch(requestsToReviewProvider);
    final toConfirm = ref
        .watch(settlementsProvider)
        .where((s) => s.toUserId == me && s.status == SettlementStatus.pending)
        .toList();

    final items = <Widget>[
      if (invites.isNotEmpty)
        _PendingTile(
          icon: LucideIcons.mailCheck,
          color: context.palette.info,
          title:
              '${invites.length} trip invitation${invites.length == 1 ? '' : 's'}',
          subtitle: 'Accept or decline',
          onTap: () => context.push(AppRoutes.invitations),
        ),
      if (requests.isNotEmpty)
        _PendingTile(
          icon: LucideIcons.userPlus,
          color: context.palette.warning,
          title:
              '${requests.length} join request${requests.length == 1 ? '' : 's'}',
          subtitle: 'Waiting for your approval',
          onTap: () =>
              context.push(AppRoutes.joinRequests(requests.first.tripId)),
        ),
      if (toConfirm.isNotEmpty)
        _PendingTile(
          icon: LucideIcons.handCoins,
          color: context.palette.positive,
          title:
              '${toConfirm.length} payment${toConfirm.length == 1 ? '' : 's'} to confirm',
          subtitle: 'Did you receive the money?',
          onTap: () => context.push(AppRoutes.settlement(toConfirm.first.id)),
        ),
    ];
    if (items.isEmpty) return const SizedBox.shrink();
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        const SectionHeader(title: 'Needs your attention'),
        SizedBox(
          height: 76,
          child: ListView.separated(
            padding: AppSpacing.screen,
            scrollDirection: Axis.horizontal,
            itemCount: items.length,
            separatorBuilder: (_, _) => const SizedBox(width: 10),
            itemBuilder: (_, i) => items[i],
          ),
        ),
      ],
    );
  }
}

class _PendingTile extends StatelessWidget {
  const _PendingTile({
    required this.icon,
    required this.color,
    required this.title,
    required this.subtitle,
    required this.onTap,
  });

  final IconData icon;
  final Color color;
  final String title;
  final String subtitle;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return SizedBox(
      width: 250,
      child: AppCard(
        onTap: onTap,
        padding: const EdgeInsets.all(12),
        child: Row(
          children: [
            IconBox(icon: icon, color: color, size: 42),
            const SizedBox(width: 10),
            Expanded(
              child: Column(
                mainAxisAlignment: MainAxisAlignment.center,
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    title,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: context.text.titleSmall,
                  ),
                  Text(
                    subtitle,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: context.text.bodySmall?.copyWith(
                      color: context.palette.muted,
                    ),
                  ),
                ],
              ),
            ),
            Icon(
              LucideIcons.chevronRight,
              size: 16,
              color: context.palette.muted,
            ),
          ],
        ),
      ),
    );
  }
}

class _MoneySummaryCard extends ConsumerWidget {
  const _MoneySummaryCard();

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final s = ref.watch(myMoneySummaryProvider);
    return Padding(
      padding: const EdgeInsets.fromLTRB(20, 20, 20, 0),
      child: Container(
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
            Row(
              children: [
                const Icon(LucideIcons.wallet, color: Colors.white70, size: 18),
                const SizedBox(width: 8),
                Expanded(
                  child: Text(
                    'Your balance across trips',
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: context.text.labelLarge?.copyWith(
                      color: Colors.white70,
                    ),
                  ),
                ),
                InkWell(
                  onTap: () => context.go(AppRoutes.expenses),
                  child: const Icon(
                    LucideIcons.arrowUpRight,
                    color: Colors.white,
                    size: 20,
                  ),
                ),
              ],
            ),
            const SizedBox(height: 10),
            Text(
              s.netCents == 0
                  ? 'All settled up'
                  : '${s.netCents > 0 ? 'You are owed' : 'You owe'} ${Money.format(s.netCents.abs())}',
              style: context.text.headlineSmall?.copyWith(color: Colors.white),
            ),
            const SizedBox(height: 14),
            Row(
              children: [
                _MoneyChip(
                  label: 'Owed to you',
                  value: Money.format(s.owedToMeCents),
                  icon: LucideIcons.arrowDownLeft,
                ),
                const SizedBox(width: 10),
                _MoneyChip(
                  label: 'You owe',
                  value: Money.format(s.iOweCents),
                  icon: LucideIcons.arrowUpRight,
                ),
                const SizedBox(width: 10),
                _MoneyChip(
                  label: 'Group spend',
                  value: Money.compact(s.totalSpentCents),
                  icon: LucideIcons.receipt,
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }
}

class _MoneyChip extends StatelessWidget {
  const _MoneyChip({
    required this.label,
    required this.value,
    required this.icon,
  });

  final String label;
  final String value;
  final IconData icon;

  @override
  Widget build(BuildContext context) {
    return Expanded(
      child: Container(
        padding: const EdgeInsets.all(10),
        decoration: BoxDecoration(
          color: Colors.white.withValues(alpha: 0.12),
          borderRadius: BorderRadius.circular(AppRadius.md),
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Icon(icon, size: 14, color: Colors.white70),
            const SizedBox(height: 6),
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
            Text(
              label,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: context.text.labelSmall?.copyWith(color: Colors.white70),
            ),
          ],
        ),
      ),
    );
  }
}

class _UpcomingItinerary extends ConsumerWidget {
  const _UpcomingItinerary();

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final now = DateTime.now();
    final items = <(Trip, ItineraryItem)>[];
    for (final t in ref.watch(myTripsProvider)) {
      if (t.status == TripStatus.cancelled) continue;
      for (final i in ref.watch(tripItineraryProvider(t.id))) {
        if (i.startsAt.isAfter(now)) items.add((t, i));
      }
    }
    items.sort((a, b) => a.$2.startsAt.compareTo(b.$2.startsAt));
    if (items.isEmpty) return const SizedBox.shrink();

    return Column(
      children: [
        const SectionHeader(title: 'Coming up on your itinerary'),
        Padding(
          padding: AppSpacing.screen,
          child: AppCard(
            padding: const EdgeInsets.symmetric(vertical: 6),
            child: Column(
              children: [
                for (final (trip, item) in items.take(3))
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
                      '${Dates.weekday(item.startsAt)} · ${Dates.time(item.startsAt)} · ${trip.title}',
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: context.text.bodySmall,
                    ),
                    onTap: () =>
                        context.push(AppRoutes.activity(trip.id, item.id)),
                  ),
              ],
            ),
          ),
        ),
      ],
    );
  }
}

class _RecentExpenses extends ConsumerWidget {
  const _RecentExpenses();

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final expenses = ref.watch(myExpensesProvider).take(3).toList();
    if (expenses.isEmpty) return const SizedBox.shrink();
    return Column(
      children: [
        SectionHeader(
          title: 'Recent expenses',
          actionLabel: 'See all',
          onAction: () => context.push(AppRoutes.allExpenses),
        ),
        for (final e in expenses) ExpenseTile(expense: e, showTrip: true),
      ],
    );
  }
}

class _RecentActivity extends ConsumerWidget {
  const _RecentActivity();

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final items = ref.watch(notificationsProvider).take(4).toList();
    if (items.isEmpty) return const SizedBox.shrink();
    return Column(
      children: [
        SectionHeader(
          title: 'Recent activity',
          actionLabel: 'View all',
          onAction: () => context.push(AppRoutes.notifications),
        ),
        for (final n in items) NotificationTile(notification: n, dense: true),
      ],
    );
  }
}

/// Guests: the next public tours, with a link to all of them.
class _GuestTours extends ConsumerWidget {
  const _GuestTours();

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final tours = ref.watch(exploreTripsProvider);
    final sync = ref.watch(syncStatusProvider);
    return Column(
      key: const Key('home-guest-tours'),
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        SectionHeader(
          title: 'Public tours',
          actionLabel: 'See all',
          onAction: () => context.go(AppRoutes.explore),
        ),
        if (tours.isEmpty)
          Padding(
            padding: AppSpacing.screen,
            child: Text(
              sync.loading
                  ? 'Loading tours…'
                  : 'No public tours are open right now. Check back soon.',
              style: context.text.bodyMedium?.copyWith(
                color: context.palette.muted,
              ),
            ),
          )
        else
          SizedBox(
            height: 228,
            child: ListView.separated(
              padding: AppSpacing.screen,
              scrollDirection: Axis.horizontal,
              itemCount: tours.length.clamp(0, 8),
              separatorBuilder: (_, _) => const SizedBox(width: 12),
              itemBuilder: (context, i) => TripMiniCard(
                trip: tours[i],
                onTap: () => context.push(AppRoutes.exploreTrip(tours[i].id)),
              ),
            ),
          ),
      ],
    );
  }
}

/// Guests: what an account adds, with Log in / Sign up.
class _GuestWelcome extends StatelessWidget {
  const _GuestWelcome();

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.fromLTRB(20, 20, 20, 0),
      child: AppCard(
        key: const Key('home-guest-welcome'),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              'Travel together with TripMate',
              style: context.text.titleMedium,
            ),
            const SizedBox(height: 6),
            Text(
              'Browse freely. With a free account you can book tours, plan '
              'your own trips, share the itinerary and split costs with your '
              'group.',
              style: context.text.bodyMedium?.copyWith(
                color: context.palette.muted,
              ),
            ),
            const SizedBox(height: 14),
            const GuestAuthButtons(expanded: true),
          ],
        ),
      ),
    );
  }
}
