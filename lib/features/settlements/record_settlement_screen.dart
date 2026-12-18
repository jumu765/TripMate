import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:material_ui/material_ui.dart';

import '../../app/not_found_screen.dart';
import '../../app/routes.dart';
import '../../core/theme/app_colors.dart';
import '../../core/utils/formatters.dart';
import '../../core/utils/validators.dart';
import '../../core/widgets/common.dart';
import '../../core/widgets/feedback.dart';
import '../../core/widgets/user_avatar.dart';
import '../../core/widgets/form_scroll_view.dart';
import '../../data/models/settlement.dart';
import '../../data/backend/backend.dart';
import '../../data/repositories/selectors.dart';

/// Record that one member paid another back.
class RecordSettlementScreen extends ConsumerStatefulWidget {
  const RecordSettlementScreen({
    super.key,
    required this.tripId,
    this.fromUserId,
    this.toUserId,
    this.amountCents,
  });

  final String tripId;
  final String? fromUserId;
  final String? toUserId;
  final int? amountCents;

  @override
  ConsumerState<RecordSettlementScreen> createState() =>
      _RecordSettlementScreenState();
}

class _RecordSettlementScreenState
    extends ConsumerState<RecordSettlementScreen> {
  final _formKey = GlobalKey<FormState>();
  late String? _from = widget.fromUserId;
  late String? _to = widget.toUserId;
  late final _amount = TextEditingController(
    text: widget.amountCents == null ? '' : Money.toInput(widget.amountCents!),
  );
  final _note = TextEditingController();
  String _method = settlementMethods.first;
  bool _saving = false;

  @override
  void initState() {
    super.initState();
    // Pre-fill with the current user's most useful suggestion.
    if (_from == null && _to == null) {
      final me = ref.read(currentUserIdProvider);
      final s = ref
          .read(tripSuggestionsProvider(widget.tripId))
          .where((s) => s.fromUserId == me || s.toUserId == me)
          .firstOrNull;
      if (s != null) {
        _from = s.fromUserId;
        _to = s.toUserId;
        _amount.text = Money.toInput(s.amountCents);
      } else {
        _from = me;
      }
    }
  }

  @override
  void dispose() {
    _amount.dispose();
    _note.dispose();
    super.dispose();
  }

  Future<void> _save() async {
    FocusScope.of(context).unfocus();
    if (!_formKey.currentState!.validate() || _saving) return;
    setState(() => _saving = true);
    try {
      final id = await ref
          .read(backendProvider)
          .recordSettlement(
            tripId: widget.tripId,
            fromUserId: _from!,
            toUserId: _to!,
            amountCents: Money.parse(_amount.text)!,
            method: _method,
            note: _note.text.trim(),
          );
      if (!mounted) return;
      final s = ref.read(settlementByIdProvider(id));
      showSuccess(
        context,
        s?.status == SettlementStatus.confirmed
            ? 'Payment recorded and confirmed'
            : 'Payment recorded — waiting for the receiver to confirm',
      );
      context.pushReplacement(AppRoutes.settlement(id));
    } on BackendFailure catch (e) {
      if (!mounted) return;
      setState(() => _saving = false);
      showError(context, e.message);
    }
  }

  @override
  Widget build(BuildContext context) {
    final trip = ref.watch(tripByIdProvider(widget.tripId));
    if (trip == null) return const NotFoundScreen(title: 'Trip not found');
    final me = ref.watch(currentUserIdProvider);
    final memberIds = ref
        .watch(activeMembersProvider(widget.tripId))
        .map((m) => m.userId)
        .toList();
    final balances = {
      for (final b in ref.watch(tripBalancesProvider(widget.tripId)))
        b.userId: b.netCents,
    };
    final recordingForOthers = _from != me && _to != me;

    DropdownMenuItem<String> item(String id) => DropdownMenuItem(
      value: id,
      child: _PersonOption(
        userId: id,
        isMe: id == me,
        netCents: balances[id] ?? 0,
      ),
    );

    return Scaffold(
      appBar: AppBar(
        title: const Text('Record a payment'),
        leading: IconButton(
          tooltip: 'Close',
          icon: const Icon(LucideIcons.x),
          onPressed: () => context.pop(),
        ),
      ),
      body: Form(
        key: _formKey,
        child: FormScrollView(
          padding: const EdgeInsets.fromLTRB(20, 8, 20, 28),
          children: [
            Text(
              trip.title,
              style: context.text.labelLarge?.copyWith(
                color: context.palette.muted,
              ),
            ),
            const SizedBox(height: 16),
            DropdownButtonFormField<String>(
              initialValue: memberIds.contains(_from) ? _from : null,
              isExpanded: true,
              decoration: const InputDecoration(
                labelText: 'Who paid',
                prefixIcon: Icon(LucideIcons.arrowUpRight, size: 20),
              ),
              items: [for (final id in memberIds) item(id)],
              validator: (v) => v == null ? 'Choose who paid' : null,
              onChanged: (v) => setState(() => _from = v),
            ),
            const SizedBox(height: 8),
            Center(
              child: IconButton.outlined(
                tooltip: 'Swap',
                onPressed: () => setState(() {
                  final t = _from;
                  _from = _to;
                  _to = t;
                }),
                icon: const Icon(LucideIcons.arrowUpDown, size: 18),
              ),
            ),
            const SizedBox(height: 8),
            DropdownButtonFormField<String>(
              key: ValueKey('to-$_to'),
              initialValue: memberIds.contains(_to) ? _to : null,
              isExpanded: true,
              decoration: const InputDecoration(
                labelText: 'Who received',
                prefixIcon: Icon(LucideIcons.arrowDownLeft, size: 20),
              ),
              items: [for (final id in memberIds) item(id)],
              validator: (v) {
                if (v == null) return 'Choose who received the money';
                if (v == _from) return 'Payer and receiver must be different';
                return null;
              },
              onChanged: (v) => setState(() => _to = v),
            ),
            const SizedBox(height: 16),
            TextFormField(
              controller: _amount,
              keyboardType: const TextInputType.numberWithOptions(
                decimal: true,
              ),
              validator: Validators.amount,
              style: context.text.titleLarge,
              decoration: const InputDecoration(
                labelText: 'Amount',
                prefixText: '৳ ',
                prefixIcon: Icon(LucideIcons.banknote, size: 20),
              ),
            ),
            const SizedBox(height: 18),
            const FieldLabel('Payment method'),
            Wrap(
              spacing: 8,
              runSpacing: 8,
              children: [
                for (final m in settlementMethods)
                  ChoiceChip(
                    label: Text(m),
                    selected: m == _method,
                    onSelected: (_) => setState(() => _method = m),
                  ),
              ],
            ),
            const SizedBox(height: 18),
            TextFormField(
              controller: _note,
              maxLength: 140,
              decoration: const InputDecoration(
                labelText: 'Note (optional)',
                hintText: 'e.g. Transaction ID or what it covers',
              ),
            ),
            const SizedBox(height: 8),
            Container(
              padding: const EdgeInsets.all(12),
              decoration: BoxDecoration(
                color: context.palette.infoContainer,
                borderRadius: BorderRadius.circular(12),
              ),
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Icon(LucideIcons.info, size: 18, color: context.palette.info),
                  const SizedBox(width: 10),
                  Expanded(
                    child: Text(
                      _to == me
                          ? 'You are the receiver, so this payment is '
                                'confirmed immediately.'
                          : recordingForOthers
                          ? 'You are recording a payment between two other '
                                'members. The receiver must confirm it.'
                          : 'The receiver must confirm this payment before '
                                'it changes balances. TripMate does not move '
                                'real money.',
                      style: context.text.bodySmall?.copyWith(
                        color: context.palette.info,
                      ),
                    ),
                  ),
                ],
              ),
            ),
            const SizedBox(height: 20),
            LoadingButton(
              label: 'Record payment',
              icon: LucideIcons.check,
              loading: _saving,
              onPressed: _save,
            ),
          ],
        ),
      ),
    );
  }
}

class _PersonOption extends ConsumerWidget {
  const _PersonOption({
    required this.userId,
    required this.isMe,
    required this.netCents,
  });

  final String userId;
  final bool isMe;
  final int netCents;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final user = ref.watch(userByIdProvider(userId));
    return Row(
      children: [
        UserAvatar(user: user, size: 26),
        const SizedBox(width: 10),
        Expanded(
          child: Text(
            isMe ? 'You' : (user?.name ?? 'Unknown'),
            overflow: TextOverflow.ellipsis,
          ),
        ),
        if (netCents != 0)
          Text(
            netCents > 0
                ? 'gets ${Money.format(netCents)}'
                : 'owes ${Money.format(-netCents)}',
            style: context.text.labelSmall?.copyWith(
              color: netCents > 0
                  ? context.palette.positive
                  : context.palette.negative,
            ),
          ),
      ],
    );
  }
}
