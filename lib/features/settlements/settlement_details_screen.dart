import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:material_ui/material_ui.dart';

import '../../app/not_found_screen.dart';
import '../../app/routes.dart';
import '../../core/theme/app_colors.dart';
import '../../core/theme/app_theme.dart';
import '../../core/utils/formatters.dart';
import '../../core/widgets/badges.dart';
import '../../core/widgets/common.dart';
import '../../core/widgets/feedback.dart';
import '../../core/widgets/user_avatar.dart';
import '../../data/models/settlement.dart';
import '../../data/backend/backend.dart';
import '../../data/repositories/selectors.dart';

class SettlementDetailsScreen extends ConsumerStatefulWidget {
  const SettlementDetailsScreen({super.key, required this.settlementId});
  final String settlementId;

  @override
  ConsumerState<SettlementDetailsScreen> createState() =>
      _SettlementDetailsScreenState();
}

class _SettlementDetailsScreenState
    extends ConsumerState<SettlementDetailsScreen> {
  bool _busy = false;

  Future<void> _setStatus(SettlementStatus status) async {
    if (status == SettlementStatus.rejected) {
      final ok = await showConfirmDialog(
        context,
        title: 'Mark as not received?',
        message:
            'The payment will be marked as disputed and will not change '
            'anyone\'s balance.',
        confirmLabel: 'Not received',
        destructive: true,
      );
      if (!ok) return;
    }
    if (_busy || !mounted) return;
    setState(() => _busy = true);
    try {
      await ref
          .read(backendProvider)
          .respondToSettlement(
            widget.settlementId,
            confirm: status == SettlementStatus.confirmed,
          );
    } on BackendFailure catch (e) {
      if (!mounted) return;
      setState(() => _busy = false);
      showError(context, e.message);
      return;
    }
    if (!mounted) return;
    setState(() => _busy = false);
    status == SettlementStatus.confirmed
        ? showSuccess(context, 'Payment confirmed. Balances updated.')
        : showInfo(context, 'Payment marked as disputed');
  }

  @override
  Widget build(BuildContext context) {
    final s = ref.watch(settlementByIdProvider(widget.settlementId));
    if (s == null) return const NotFoundScreen(title: 'Payment not found');
    final me = ref.watch(currentUserIdProvider);
    final from = ref.watch(userByIdProvider(s.fromUserId));
    final to = ref.watch(userByIdProvider(s.toUserId));
    final recorder = ref.watch(userByIdProvider(s.recordedBy));
    final trip = ref.watch(tripByIdProvider(s.tripId));
    final canConfirm = s.toUserId == me && s.status == SettlementStatus.pending;

    return Scaffold(
      appBar: AppBar(title: const Text('Payment details')),
      body: ListView(
        padding: const EdgeInsets.fromLTRB(20, 8, 20, 32),
        children: [
          AppCard(
            padding: const EdgeInsets.all(20),
            child: Column(
              children: [
                Row(
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: [
                    _Party(
                      label: 'From',
                      name: s.fromUserId == me ? 'You' : from?.name ?? '?',
                      avatar: UserAvatar(user: from, size: 56),
                    ),
                    Padding(
                      padding: const EdgeInsets.symmetric(horizontal: 16),
                      child: Icon(
                        LucideIcons.arrowRight,
                        color: context.colors.primary,
                      ),
                    ),
                    _Party(
                      label: 'To',
                      name: s.toUserId == me ? 'You' : to?.name ?? '?',
                      avatar: UserAvatar(user: to, size: 56),
                    ),
                  ],
                ),
                const SizedBox(height: 18),
                Text(
                  Money.format(s.amountCents),
                  style: context.text.displaySmall,
                ),
                const SizedBox(height: 8),
                SettlementStatusBadge(s.status),
              ],
            ),
          ),
          const SizedBox(height: 16),
          AppCard(
            padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
            child: Column(
              children: [
                InfoRow(
                  icon: LucideIcons.banknote,
                  label: 'Method',
                  value: s.method,
                ),
                InfoRow(
                  icon: LucideIcons.calendarDays,
                  label: 'Recorded',
                  value:
                      '${Dates.weekday(s.recordedAt)}, ${Dates.time(s.recordedAt)} '
                      'by ${s.recordedBy == me ? 'you' : recorder?.name ?? 'a member'}',
                ),
                if (s.resolvedAt != null)
                  InfoRow(
                    icon: s.status == SettlementStatus.confirmed
                        ? LucideIcons.circleCheck
                        : LucideIcons.circleX,
                    label: s.status == SettlementStatus.confirmed
                        ? 'Confirmed'
                        : 'Disputed',
                    value:
                        '${Dates.weekday(s.resolvedAt!)}, ${Dates.time(s.resolvedAt!)}',
                  ),
                if (trip != null)
                  InfoRow(
                    icon: LucideIcons.map,
                    label: 'Trip',
                    value: trip.title,
                    trailing: IconButton(
                      tooltip: 'Open settlements',
                      icon: const Icon(LucideIcons.chevronRight, size: 18),
                      onPressed: () => context.push(
                        AppRoutes.trip(trip.id, tab: 'settlements'),
                      ),
                    ),
                  ),
                if (s.note.isNotEmpty)
                  InfoRow(
                    icon: LucideIcons.messageSquare,
                    label: 'Note',
                    value: s.note,
                  ),
              ],
            ),
          ),
          const SizedBox(height: 20),
          if (canConfirm) ...[
            Text(
              'Did you receive this money?',
              textAlign: TextAlign.center,
              style: context.text.titleMedium,
            ),
            const SizedBox(height: 12),
            Row(
              children: [
                Expanded(
                  child: OutlinedButton(
                    onPressed: _busy
                        ? null
                        : () => _setStatus(SettlementStatus.rejected),
                    child: const Text('Not received'),
                  ),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: LoadingButton(
                    label: 'Yes, confirm',
                    loading: _busy,
                    onPressed: () => _setStatus(SettlementStatus.confirmed),
                  ),
                ),
              ],
            ),
          ] else if (s.status == SettlementStatus.pending)
            Container(
              padding: const EdgeInsets.all(14),
              decoration: BoxDecoration(
                color: context.palette.warningContainer,
                borderRadius: BorderRadius.circular(AppRadius.md),
              ),
              child: Row(
                children: [
                  Icon(LucideIcons.clock, color: context.palette.warning),
                  const SizedBox(width: 10),
                  Expanded(
                    child: Text(
                      'Waiting for ${to?.name ?? 'the receiver'} to confirm. '
                      'It will count towards balances once confirmed.',
                      style: context.text.bodySmall?.copyWith(
                        color: context.palette.warning,
                      ),
                    ),
                  ),
                ],
              ),
            ),
          const SizedBox(height: 16),
          Text(
            'A recorded payment is what members say happened. TripMate does '
            'not verify or transfer real money.',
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

class _Party extends StatelessWidget {
  const _Party({required this.label, required this.name, required this.avatar});
  final String label;
  final String name;
  final Widget avatar;

  @override
  Widget build(BuildContext context) {
    return SizedBox(
      width: 96,
      child: Column(
        children: [
          avatar,
          const SizedBox(height: 6),
          Text(
            label,
            style: context.text.labelSmall?.copyWith(
              color: context.palette.muted,
            ),
          ),
          Text(
            name,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            textAlign: TextAlign.center,
            style: context.text.titleSmall,
          ),
        ],
      ),
    );
  }
}
