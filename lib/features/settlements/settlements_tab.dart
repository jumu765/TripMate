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
import '../../data/models/trip.dart';
import '../../data/models/trip_member.dart';
import '../../data/repositories/selectors.dart';
import '../trips/widgets/workspace_tab.dart';
import 'widgets/settlement_widgets.dart';

class SettlementsTab extends ConsumerWidget {
  const SettlementsTab({super.key, required this.trip, required this.role});

  final Trip trip;
  final TripRole role;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final me = ref.watch(currentUserIdProvider);
    final balances = ref.watch(tripBalancesProvider(trip.id));
    final suggestions = ref.watch(tripSuggestionsProvider(trip.id));
    final history = ref.watch(tripSettlementsProvider(trip.id));
    final mine = balances.where((b) => b.userId == me).firstOrNull;
    final net = mine?.netCents ?? 0;
    final maxAbs = balances.fold(
      0,
      (a, b) => b.netCents.abs() > a ? b.netCents.abs() : a,
    );
    final mySuggestions = suggestions
        .where((s) => s.fromUserId == me || s.toUserId == me)
        .toList();
    final otherSuggestions = suggestions
        .where((s) => s.fromUserId != me && s.toUserId != me)
        .toList();

    return WorkspaceTab(
      storageKey: 'settlements',
      slivers: [
        SliverPadding(
          padding: const EdgeInsets.fromLTRB(20, 16, 20, 0),
          sliver: SliverToBoxAdapter(
            child: Container(
              padding: const EdgeInsets.all(16),
              decoration: BoxDecoration(
                color: net == 0
                    ? context.palette.surfaceAlt
                    : net > 0
                    ? context.palette.positiveContainer
                    : context.palette.negativeContainer,
                borderRadius: BorderRadius.circular(AppRadius.lg),
              ),
              child: Row(
                children: [
                  Icon(
                    net == 0
                        ? LucideIcons.circleCheck
                        : net > 0
                        ? LucideIcons.arrowDownLeft
                        : LucideIcons.arrowUpRight,
                    color: net == 0
                        ? context.palette.muted
                        : net > 0
                        ? context.palette.positive
                        : context.palette.negative,
                    size: 28,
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
                          style: context.text.labelLarge,
                        ),
                        Text(
                          Money.format(net.abs()),
                          style: context.text.headlineSmall?.copyWith(
                            color: net == 0
                                ? null
                                : net > 0
                                ? context.palette.positive
                                : context.palette.negative,
                          ),
                        ),
                        if (mine != null)
                          Text(
                            'You paid ${Money.format(mine.paidCents)} · your share '
                            '${Money.format(mine.shareCents)}',
                            style: context.text.bodySmall,
                          ),
                      ],
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),

        // ---- Suggestions ----
        SliverToBoxAdapter(
          child: SectionHeader(
            title: suggestions.isEmpty
                ? 'Suggested payments'
                : 'Suggested payments (${suggestions.length})',
          ),
        ),
        if (suggestions.isEmpty)
          SliverToBoxAdapter(
            child: Padding(
              padding: AppSpacing.screen,
              child: AppCard(
                child: Row(
                  children: [
                    Icon(
                      LucideIcons.partyPopper,
                      color: context.palette.positive,
                    ),
                    const SizedBox(width: 12),
                    Expanded(
                      child: Text(
                        'Everyone is settled up. Nothing to pay.',
                        style: context.text.bodyMedium,
                      ),
                    ),
                  ],
                ),
              ),
            ),
          )
        else
          SliverPadding(
            padding: AppSpacing.screen,
            sliver: SliverList.list(
              children: [
                Padding(
                  padding: const EdgeInsets.only(bottom: 10),
                  child: Text(
                    'The fewest payments that would settle everyone, based on '
                    'expenses and confirmed settlements.',
                    style: context.text.bodySmall?.copyWith(
                      color: context.palette.muted,
                    ),
                  ),
                ),
                for (final s in [...mySuggestions, ...otherSuggestions])
                  Padding(
                    padding: const EdgeInsets.only(bottom: 10),
                    child: SuggestionTile(tripId: trip.id, suggestion: s),
                  ),
              ],
            ),
          ),

        // ---- Balances ----
        const SliverToBoxAdapter(
          child: SectionHeader(title: 'Member balances'),
        ),
        SliverPadding(
          padding: AppSpacing.screen,
          sliver: SliverToBoxAdapter(
            child: AppCard(
              padding: const EdgeInsets.symmetric(vertical: 4),
              child: Column(
                children: [
                  for (final b in balances)
                    BalanceRow(balance: b, maxAbsCents: maxAbs),
                ],
              ),
            ),
          ),
        ),

        // ---- History ----
        SliverToBoxAdapter(
          child: SectionHeader(
            title: 'Settlement history',
            actionLabel: 'Record',
            onAction: () => context.push(AppRoutes.recordSettlement(trip.id)),
          ),
        ),
        if (history.isEmpty)
          const SliverToBoxAdapter(
            child: EmptyState(
              icon: LucideIcons.history,
              title: 'No payments recorded',
              message:
                  'When someone pays another member back, record it here so '
                  'balances stay accurate.',
              compact: true,
            ),
          )
        else
          SliverList.builder(
            itemCount: history.length,
            itemBuilder: (_, i) => SettlementTile(settlement: history[i]),
          ),
        SliverToBoxAdapter(
          child: Padding(
            padding: const EdgeInsets.fromLTRB(20, 16, 20, 0),
            child: Text(
              'TripMate records repayments; it does not transfer money. '
              'A payment only counts once the receiver confirms it.',
              textAlign: TextAlign.center,
              style: context.text.bodySmall?.copyWith(
                color: context.palette.muted,
              ),
            ),
          ),
        ),
      ],
    );
  }
}
