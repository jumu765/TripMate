import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:material_ui/material_ui.dart';

import '../../../app/routes.dart';
import '../../../core/logic/balance_calculator.dart';
import '../../../core/theme/app_colors.dart';
import '../../../core/theme/app_theme.dart';
import '../../../core/utils/formatters.dart';
import '../../../core/widgets/badges.dart';
import '../../../core/widgets/common.dart';
import '../../../core/widgets/user_avatar.dart';
import '../../../data/models/settlement.dart';
import '../../../data/repositories/selectors.dart';

/// A member's net position with a centred bar (left = owes, right = owed).
class BalanceRow extends ConsumerWidget {
  const BalanceRow({
    super.key,
    required this.balance,
    required this.maxAbsCents,
  });

  final MemberBalance balance;
  final int maxAbsCents;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final user = ref.watch(userByIdProvider(balance.userId));
    final me = ref.watch(currentUserIdProvider);
    final net = balance.netCents;
    final fraction = maxAbsCents == 0 ? 0.0 : net.abs() / maxAbsCents;
    final color = net >= 0
        ? context.palette.positive
        : context.palette.negative;

    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 10),
      child: Column(
        children: [
          Row(
            children: [
              UserAvatar(user: user, size: 36),
              const SizedBox(width: 10),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      balance.userId == me ? 'You' : (user?.name ?? 'Unknown'),
                      style: context.text.titleSmall,
                    ),
                    Text(
                      'Paid ${Money.format(balance.paidCents)} · '
                      'Share ${Money.format(balance.shareCents)}',
                      style: context.text.bodySmall?.copyWith(
                        color: context.palette.muted,
                      ),
                    ),
                  ],
                ),
              ),
              Column(
                crossAxisAlignment: CrossAxisAlignment.end,
                children: [
                  AmountText(net, style: context.text.titleSmall),
                  Text(
                    net == 0
                        ? 'settled'
                        : net > 0
                        ? 'gets back'
                        : 'owes',
                    style: context.text.labelSmall?.copyWith(
                      color: context.palette.muted,
                    ),
                  ),
                ],
              ),
            ],
          ),
          const SizedBox(height: 8),
          SizedBox(
            height: 6,
            child: Row(
              children: [
                Expanded(
                  child: Align(
                    alignment: Alignment.centerRight,
                    child: FractionallySizedBox(
                      widthFactor: net < 0 ? fraction : 0,
                      child: Container(
                        decoration: BoxDecoration(
                          color: color,
                          borderRadius: const BorderRadius.horizontal(
                            left: Radius.circular(3),
                          ),
                        ),
                      ),
                    ),
                  ),
                ),
                Container(width: 2, color: context.colors.outlineVariant),
                Expanded(
                  child: Align(
                    alignment: Alignment.centerLeft,
                    child: FractionallySizedBox(
                      widthFactor: net > 0 ? fraction : 0,
                      child: Container(
                        decoration: BoxDecoration(
                          color: color,
                          borderRadius: const BorderRadius.horizontal(
                            right: Radius.circular(3),
                          ),
                        ),
                      ),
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

/// "A pays B ৳X" suggestion with a shortcut to record it.
class SuggestionTile extends ConsumerWidget {
  const SuggestionTile({
    super.key,
    required this.tripId,
    required this.suggestion,
    this.canRecord = true,
  });

  final String tripId;
  final SettlementSuggestion suggestion;
  final bool canRecord;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final me = ref.watch(currentUserIdProvider);
    final from = ref.watch(userByIdProvider(suggestion.fromUserId));
    final to = ref.watch(userByIdProvider(suggestion.toUserId));
    final involvesMe = suggestion.fromUserId == me || suggestion.toUserId == me;
    String name(String id, String? n) =>
        id == me ? 'You' : firstNameOf(n ?? '?');

    return AppCard(
      padding: const EdgeInsets.all(12),
      borderColor: involvesMe
          ? context.colors.primary.withValues(alpha: 0.5)
          : null,
      child: Row(
        children: [
          UserAvatar(user: from, size: 34),
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 6),
            child: Icon(
              LucideIcons.arrowRight,
              size: 16,
              color: context.palette.muted,
            ),
          ),
          UserAvatar(user: to, size: 34),
          const SizedBox(width: 10),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  '${name(suggestion.fromUserId, from?.name)} → ${name(suggestion.toUserId, to?.name)}',
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: context.text.titleSmall,
                ),
                Text(
                  Money.format(suggestion.amountCents),
                  style: context.text.titleMedium?.copyWith(
                    fontWeight: FontWeight.w800,
                    color: context.colors.primary,
                  ),
                ),
              ],
            ),
          ),
          if (canRecord)
            FilledButton.tonal(
              style: FilledButton.styleFrom(
                minimumSize: const Size(0, 38),
                padding: const EdgeInsets.symmetric(horizontal: 14),
              ),
              onPressed: () => context.push(
                AppRoutes.recordSettlement(
                  tripId,
                  from: suggestion.fromUserId,
                  to: suggestion.toUserId,
                  amountCents: suggestion.amountCents,
                ),
              ),
              child: const Text('Record'),
            ),
        ],
      ),
    );
  }
}

/// One settlement in the history list.
class SettlementTile extends ConsumerWidget {
  const SettlementTile({
    super.key,
    required this.settlement,
    this.showTrip = false,
  });

  final Settlement settlement;
  final bool showTrip;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final s = settlement;
    final me = ref.watch(currentUserIdProvider);
    final from = ref.watch(userByIdProvider(s.fromUserId));
    final to = ref.watch(userByIdProvider(s.toUserId));
    final trip = showTrip ? ref.watch(tripByIdProvider(s.tripId)) : null;
    String name(String id, String? n) =>
        id == me ? 'You' : firstNameOf(n ?? '?');

    return InkWell(
      onTap: () => context.push(AppRoutes.settlement(s.id)),
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 10),
        child: Row(
          children: [
            Container(
              width: 44,
              height: 44,
              decoration: BoxDecoration(
                color: context.palette.surfaceAlt,
                borderRadius: BorderRadius.circular(AppRadius.md),
              ),
              child: Icon(
                LucideIcons.arrowRightLeft,
                color: context.colors.primary,
                size: 20,
              ),
            ),
            const SizedBox(width: 12),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    '${name(s.fromUserId, from?.name)} paid ${name(s.toUserId, to?.name)}',
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: context.text.titleSmall,
                  ),
                  const SizedBox(height: 2),
                  Text(
                    [
                      s.method,
                      Dates.relative(s.recordedAt),
                      if (trip != null) trip.title,
                    ].join(' · '),
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: context.text.bodySmall?.copyWith(
                      color: context.palette.muted,
                    ),
                  ),
                ],
              ),
            ),
            const SizedBox(width: 8),
            ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 120),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.end,
                children: [
                  FittedBox(
                    fit: BoxFit.scaleDown,
                    child: Text(
                      Money.format(s.amountCents),
                      style: context.text.titleSmall?.copyWith(
                        fontWeight: FontWeight.w800,
                      ),
                    ),
                  ),
                  const SizedBox(height: 4),
                  SettlementStatusBadge(s.status),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}
