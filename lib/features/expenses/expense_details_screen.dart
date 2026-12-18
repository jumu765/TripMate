import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:material_ui/material_ui.dart';

import '../../app/not_found_screen.dart';
import '../../app/routes.dart';
import '../../core/theme/app_colors.dart';
import '../../core/theme/app_theme.dart';
import '../../core/utils/formatters.dart';
import '../../core/utils/image_source.dart';
import '../../core/widgets/common.dart';
import '../../core/widgets/feedback.dart';
import '../../core/widgets/user_avatar.dart';
import '../../core/widgets/visuals.dart';
import '../../data/backend/backend.dart';
import '../../data/repositories/selectors.dart';

class ExpenseDetailsScreen extends ConsumerWidget {
  const ExpenseDetailsScreen({super.key, required this.expenseId});
  final String expenseId;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final e = ref.watch(expenseByIdProvider(expenseId));
    if (e == null) {
      return const NotFoundScreen(
        title: 'Expense not found',
        message: 'It may have been deleted.',
      );
    }
    final trip = ref.watch(tripByIdProvider(e.tripId));
    final me = ref.watch(currentUserIdProvider);
    final role = ref.watch(myRoleProvider(e.tripId));
    final payer = ref.watch(userByIdProvider(e.paidBy));
    final creator = ref.watch(userByIdProvider(e.createdBy));
    final visual = e.category.visual;
    final canEdit =
        role != null &&
        (role.canEditTrip || e.createdBy == me || e.paidBy == me);

    Future<void> delete() async {
      final ok = await showConfirmDialog(
        context,
        title: 'Delete this expense?',
        message:
            '"${e.title}" (${Money.format(e.amountCents)}) will be removed and '
            'everyone\'s balances will be recalculated.',
        confirmLabel: 'Delete',
        destructive: true,
      );
      if (!ok || !context.mounted) return;
      final router = GoRouter.of(context);
      final deleted = await runWithProgress(
        context,
        () => ref.read(backendProvider).deleteExpense(e.id),
        label: 'Deleting…',
        success: 'Expense deleted. Balances updated.',
      );
      if (deleted) router.pop();
    }

    final participants = e.shares.entries.toList()
      ..sort((a, b) => b.value.compareTo(a.value));

    return Scaffold(
      appBar: AppBar(
        title: const Text('Expense'),
        actions: [
          if (canEdit) ...[
            IconButton(
              tooltip: 'Edit',
              icon: const Icon(LucideIcons.pencil),
              onPressed: () => context.push(AppRoutes.editExpense(e.id)),
            ),
            IconButton(
              tooltip: 'Delete',
              icon: const Icon(LucideIcons.trash2),
              onPressed: delete,
            ),
          ],
        ],
      ),
      body: ListView(
        padding: const EdgeInsets.fromLTRB(20, 8, 20, 32),
        children: [
          Center(
            child: IconBox(icon: visual.icon, color: visual.color, size: 64),
          ),
          const SizedBox(height: 14),
          Center(
            child: Text(
              e.title,
              textAlign: TextAlign.center,
              style: context.text.titleLarge,
            ),
          ),
          const SizedBox(height: 6),
          Center(
            child: Text(
              Money.format(e.amountCents),
              style: context.text.displaySmall,
            ),
          ),
          const SizedBox(height: 4),
          Center(
            child: Text(
              '${e.category.label} · ${Dates.weekday(e.date)}',
              style: context.text.bodyMedium?.copyWith(
                color: context.palette.muted,
              ),
            ),
          ),
          const SizedBox(height: 20),
          AppCard(
            padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
            child: Column(
              children: [
                InfoRow(
                  icon: LucideIcons.wallet,
                  label: 'Paid by',
                  value: e.paidBy == me ? 'You' : (payer?.name ?? 'Unknown'),
                  trailing: UserAvatar(user: payer, size: 32),
                ),
                if (trip != null)
                  InfoRow(
                    icon: LucideIcons.map,
                    label: 'Trip',
                    value: trip.title,
                    trailing: IconButton(
                      tooltip: 'Open trip',
                      icon: const Icon(LucideIcons.chevronRight, size: 18),
                      onPressed: () => context.push(
                        AppRoutes.trip(trip.id, tab: 'expenses'),
                      ),
                    ),
                  ),
                InfoRow(
                  icon: LucideIcons.split,
                  label: 'Split',
                  value:
                      '${e.splitMethod.label} between ${e.shares.length} '
                      '${e.shares.length == 1 ? 'person' : 'people'}',
                ),
              ],
            ),
          ),
          const SizedBox(height: 20),
          Text('Who owes what', style: context.text.titleMedium),
          const SizedBox(height: 10),
          AppCard(
            padding: const EdgeInsets.symmetric(vertical: 6),
            child: Column(
              children: [
                for (final entry in participants)
                  _ShareRow(
                    userId: entry.key,
                    shareCents: entry.value,
                    totalCents: e.amountCents,
                    isPayer: entry.key == e.paidBy,
                    isMe: entry.key == me,
                    payerName: e.paidBy == me
                        ? 'you'
                        : firstNameOf(payer?.name ?? 'payer'),
                  ),
                if (!e.shares.containsKey(e.paidBy))
                  Padding(
                    padding: const EdgeInsets.fromLTRB(16, 4, 16, 10),
                    child: Text(
                      '${payer?.name ?? 'The payer'} paid but is not part of '
                      'this split.',
                      style: context.text.bodySmall?.copyWith(
                        color: context.palette.muted,
                      ),
                    ),
                  ),
              ],
            ),
          ),
          if (e.hasReceipt) ...[
            const SizedBox(height: 20),
            Text('Receipt', style: context.text.titleMedium),
            const SizedBox(height: 10),
            ClipRRect(
              borderRadius: BorderRadius.circular(AppRadius.lg),
              child: e.receiptPath != null
                  ? SizedBox(
                      height: 220,
                      width: double.infinity,
                      child: imageFor(e.receiptPath!),
                    )
                  : Container(
                      height: 140,
                      color: context.palette.surfaceAlt,
                      alignment: Alignment.center,
                      child: Column(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Icon(
                            LucideIcons.receiptText,
                            size: 40,
                            color: context.palette.muted,
                          ),
                          const SizedBox(height: 8),
                          Text(
                            'Sample receipt (demo data)',
                            style: context.text.labelMedium?.copyWith(
                              color: context.palette.muted,
                            ),
                          ),
                        ],
                      ),
                    ),
            ),
          ],
          if (e.notes.isNotEmpty) ...[
            const SizedBox(height: 20),
            Text('Notes', style: context.text.titleMedium),
            const SizedBox(height: 8),
            AppCard(child: Text(e.notes, style: context.text.bodyLarge)),
          ],
          const SizedBox(height: 20),
          Text(
            'Added by ${e.createdBy == me ? 'you' : creator?.name ?? 'a member'}',
            textAlign: TextAlign.center,
            style: context.text.bodySmall?.copyWith(
              color: context.palette.muted,
            ),
          ),
        ],
      ),
    );
  }
}

class _ShareRow extends ConsumerWidget {
  const _ShareRow({
    required this.userId,
    required this.shareCents,
    required this.totalCents,
    required this.isPayer,
    required this.isMe,
    required this.payerName,
  });

  final String userId;
  final int shareCents;
  final int totalCents;
  final bool isPayer;
  final bool isMe;
  final String payerName;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final user = ref.watch(userByIdProvider(userId));
    final pct = totalCents == 0 ? 0 : shareCents * 100 / totalCents;
    return ListTile(
      leading: UserAvatar(user: user, size: 38),
      title: Text(
        isMe ? 'You' : (user?.name ?? 'Unknown'),
        style: context.text.titleSmall,
      ),
      subtitle: Text(
        isPayer
            ? 'Paid · own share ${pct.toStringAsFixed(pct % 1 == 0 ? 0 : 1)}%'
            : '${isMe ? 'Owe' : 'Owes'} $payerName · ${pct.toStringAsFixed(pct % 1 == 0 ? 0 : 1)}%',
        style: context.text.bodySmall,
      ),
      trailing: Text(
        Money.format(shareCents),
        style: context.text.titleSmall?.copyWith(
          fontWeight: FontWeight.w800,
          color: isPayer ? null : context.palette.negative,
        ),
      ),
    );
  }
}
