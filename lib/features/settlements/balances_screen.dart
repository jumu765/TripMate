import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:material_ui/material_ui.dart';

import '../../app/routes.dart';
import '../../core/theme/app_colors.dart';
import '../../core/utils/formatters.dart';
import '../../core/widgets/common.dart';
import '../../core/widgets/states.dart';
import '../../data/models/settlement.dart';
import '../../data/repositories/repositories.dart';
import '../../data/repositories/selectors.dart';
import 'widgets/settlement_widgets.dart';

/// Balance summary across all trips: what you owe, what you're owed,
/// payments to settle and settlement history.
class BalancesScreen extends ConsumerWidget {
  const BalancesScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final me = ref.watch(currentUserIdProvider);
    final summary = ref.watch(myMoneySummaryProvider);
    final trips = ref.watch(myTripsProvider);
    final tripIds = trips.map((t) => t.id).toSet();
    final history =
        ref
            .watch(settlementsProvider)
            .where(
              (s) =>
                  tripIds.contains(s.tripId) &&
                  (s.fromUserId == me || s.toUserId == me),
            )
            .toList()
          ..sort((a, b) => b.recordedAt.compareTo(a.recordedAt));
    final toConfirm = history
        .where((s) => s.toUserId == me && s.status == SettlementStatus.pending)
        .toList();

    // My suggested payments, per trip.
    final mine = [
      for (final t in trips)
        for (final s in ref.watch(tripSuggestionsProvider(t.id)))
          if (s.fromUserId == me || s.toUserId == me) (t, s),
    ];
    final iPay = mine.where((e) => e.$2.fromUserId == me).toList();
    final iGet = mine.where((e) => e.$2.toUserId == me).toList();

    return DefaultTabController(
      length: 2,
      child: Scaffold(
        appBar: AppBar(
          title: const Text('Balances'),
          bottom: const TabBar(
            tabs: [
              Tab(text: 'To settle'),
              Tab(text: 'History'),
            ],
          ),
        ),
        body: TabBarView(
          children: [
            ListView(
              padding: const EdgeInsets.fromLTRB(20, 16, 20, 32),
              children: [
                GridView.count(
                  crossAxisCount: 2,
                  shrinkWrap: true,
                  physics: const NeverScrollableScrollPhysics(),
                  mainAxisSpacing: 10,
                  crossAxisSpacing: 10,
                  childAspectRatio: 1.3,
                  children: [
                    StatTile(
                      label: 'You owe',
                      value: Money.format(summary.iOweCents),
                      icon: LucideIcons.arrowUpRight,
                      color: context.palette.negative,
                    ),
                    StatTile(
                      label: 'You are owed',
                      value: Money.format(summary.owedToMeCents),
                      icon: LucideIcons.arrowDownLeft,
                      color: context.palette.positive,
                    ),
                    StatTile(
                      label: 'Settled amount',
                      value: Money.format(summary.settledCents),
                      icon: LucideIcons.circleCheck,
                      color: context.colors.primary,
                    ),
                    StatTile(
                      label: 'Outstanding',
                      value: Money.format(
                        summary.owedToMeCents + summary.iOweCents,
                      ),
                      icon: LucideIcons.hourglass,
                      color: context.palette.warning,
                      caption: '${summary.pendingSettlements} pending',
                    ),
                  ],
                ),
                if (toConfirm.isNotEmpty) ...[
                  const SizedBox(height: 20),
                  Text(
                    'Waiting for your confirmation',
                    style: context.text.titleMedium,
                  ),
                  const SizedBox(height: 8),
                  AppCard(
                    padding: EdgeInsets.zero,
                    child: Column(
                      children: [
                        for (final s in toConfirm)
                          SettlementTile(settlement: s, showTrip: true),
                      ],
                    ),
                  ),
                ],
                const SizedBox(height: 20),
                Text('You need to pay', style: context.text.titleMedium),
                const SizedBox(height: 8),
                if (iPay.isEmpty)
                  _Nothing(text: 'You do not owe anyone. Nice!')
                else
                  for (final (trip, s) in iPay)
                    Padding(
                      padding: const EdgeInsets.only(bottom: 10),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          _TripLabel(title: trip.title, tripId: trip.id),
                          SuggestionTile(tripId: trip.id, suggestion: s),
                        ],
                      ),
                    ),
                const SizedBox(height: 12),
                Text('You will receive', style: context.text.titleMedium),
                const SizedBox(height: 8),
                if (iGet.isEmpty)
                  _Nothing(text: 'Nobody owes you money right now.')
                else
                  for (final (trip, s) in iGet)
                    Padding(
                      padding: const EdgeInsets.only(bottom: 10),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          _TripLabel(title: trip.title, tripId: trip.id),
                          SuggestionTile(tripId: trip.id, suggestion: s),
                        ],
                      ),
                    ),
              ],
            ),
            history.isEmpty
                ? const EmptyState(
                    icon: LucideIcons.history,
                    title: 'No settlements yet',
                    message:
                        'Payments you send or receive will be listed here.',
                  )
                : ListView.separated(
                    padding: const EdgeInsets.symmetric(vertical: 12),
                    itemCount: history.length,
                    separatorBuilder: (_, _) => const Divider(indent: 76),
                    itemBuilder: (_, i) =>
                        SettlementTile(settlement: history[i], showTrip: true),
                  ),
          ],
        ),
      ),
    );
  }
}

class _TripLabel extends StatelessWidget {
  const _TripLabel({required this.title, required this.tripId});
  final String title;
  final String tripId;

  @override
  Widget build(BuildContext context) {
    return InkWell(
      onTap: () => context.push(AppRoutes.trip(tripId, tab: 'settlements')),
      child: Padding(
        padding: const EdgeInsets.only(bottom: 6, left: 2),
        child: Text(
          title,
          style: context.text.labelMedium?.copyWith(
            color: context.palette.muted,
          ),
        ),
      ),
    );
  }
}

class _Nothing extends StatelessWidget {
  const _Nothing({required this.text});
  final String text;

  @override
  Widget build(BuildContext context) {
    return AppCard(
      child: Row(
        children: [
          Icon(LucideIcons.circleCheck, color: context.palette.positive),
          const SizedBox(width: 10),
          Expanded(child: Text(text, style: context.text.bodyMedium)),
        ],
      ),
    );
  }
}
