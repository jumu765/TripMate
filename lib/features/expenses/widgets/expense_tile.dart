import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:material_ui/material_ui.dart';

import '../../../app/routes.dart';
import '../../../core/theme/app_colors.dart';
import '../../../core/utils/formatters.dart';
import '../../../core/widgets/common.dart';
import '../../../core/widgets/visuals.dart';
import '../../../data/models/expense.dart';
import '../../../data/repositories/selectors.dart';

/// One expense row: category icon, title, payer and the user's share.
class ExpenseTile extends ConsumerWidget {
  const ExpenseTile({super.key, required this.expense, this.showTrip = false});

  final Expense expense;
  final bool showTrip;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final me = ref.watch(currentUserIdProvider);
    final payer = ref.watch(userByIdProvider(expense.paidBy));
    final trip = showTrip ? ref.watch(tripByIdProvider(expense.tripId)) : null;
    final visual = expense.category.visual;
    final paidByMe = expense.paidBy == me;
    final myShare = expense.shareOf(me);

    final String subtitle = [
      paidByMe ? 'You paid' : '${firstNameOf(payer?.name ?? 'Someone')} paid',
      if (trip != null) trip.title else Dates.dayShort(expense.date),
    ].join(' · ');

    // What this expense means for me: lent (+) or borrowed (-).
    final effect = paidByMe ? expense.amountCents - myShare : -myShare;

    return InkWell(
      onTap: () => context.push(AppRoutes.expense(expense.id)),
      borderRadius: BorderRadius.circular(14),
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 10),
        child: Row(
          children: [
            IconBox(icon: visual.icon, color: visual.color, size: 44),
            const SizedBox(width: 12),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: [
                      Flexible(
                        child: Text(
                          expense.title,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: context.text.titleSmall,
                        ),
                      ),
                      if (expense.hasReceipt) ...[
                        const SizedBox(width: 6),
                        Icon(
                          LucideIcons.paperclip,
                          size: 13,
                          color: context.palette.muted,
                        ),
                      ],
                    ],
                  ),
                  const SizedBox(height: 2),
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
            const SizedBox(width: 8),
            Column(
              crossAxisAlignment: CrossAxisAlignment.end,
              children: [
                Text(
                  Money.format(expense.amountCents),
                  style: context.text.titleSmall?.copyWith(
                    fontWeight: FontWeight.w800,
                  ),
                ),
                const SizedBox(height: 2),
                Text(
                  effect == 0
                      ? (myShare == 0 ? 'Not involved' : 'Settled')
                      : effect > 0
                      ? 'You lent ${Money.format(effect)}'
                      : 'You owe ${Money.format(-effect)}',
                  style: context.text.labelSmall?.copyWith(
                    color: effect == 0
                        ? context.palette.muted
                        : effect > 0
                        ? context.palette.positive
                        : context.palette.negative,
                    fontWeight: FontWeight.w600,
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
