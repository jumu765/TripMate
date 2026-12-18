import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:material_ui/material_ui.dart';

import '../../../core/logic/split_calculator.dart';
import '../../../core/theme/app_colors.dart';
import '../../../core/theme/app_theme.dart';
import '../../../core/utils/formatters.dart';
import '../../../core/widgets/common.dart';
import '../../../core/widgets/user_avatar.dart';
import '../../../data/models/expense.dart';
import '../../../data/repositories/selectors.dart';

/// Holds the split configuration while the user edits an expense.
///
/// The actual arithmetic lives in [SplitCalculator] so it can be unit
/// tested and reused by the backend later.
class SplitController extends ChangeNotifier {
  SplitController({
    required List<String> memberIds,
    Set<String>? participants,
    this.method = SplitMethod.equal,
    Map<String, int>? initialShares,
    int initialTotal = 0,
  }) : _memberIds = memberIds,
       participants = participants ?? memberIds.toSet() {
    for (final id in memberIds) {
      final share = initialShares?[id];
      amountControllers[id] = TextEditingController(
        text: share == null || share == 0 ? '' : Money.toInput(share),
      )..addListener(notifyListeners);
      final pct = (share == null || initialTotal == 0)
          ? ''
          : _trimPercent(share * 100 / initialTotal);
      percentControllers[id] = TextEditingController(text: pct)
        ..addListener(notifyListeners);
    }
  }

  final List<String> _memberIds;
  Set<String> participants;
  SplitMethod method;
  final Map<String, TextEditingController> amountControllers = {};
  final Map<String, TextEditingController> percentControllers = {};

  /// Participants in the same order as the member list (stable rounding).
  List<String> get orderedParticipants =>
      _memberIds.where(participants.contains).toList();

  static String _trimPercent(double v) {
    final s = v.toStringAsFixed(2);
    return s.replaceFirst(RegExp(r'\.?0+$'), '');
  }

  void toggle(String id) {
    participants.contains(id) ? participants.remove(id) : participants.add(id);
    notifyListeners();
  }

  void selectAll(bool all) {
    participants = all ? _memberIds.toSet() : <String>{};
    notifyListeners();
  }

  void setMethod(SplitMethod m) {
    method = m;
    notifyListeners();
  }

  /// Fill percentages evenly (helpful starting point).
  void distributePercentEvenly() {
    final ids = orderedParticipants;
    if (ids.isEmpty) return;
    final shares = SplitCalculator.equal(10000, ids); // basis points
    for (final id in ids) {
      percentControllers[id]!.text = _trimPercent(shares[id]! / 100);
    }
  }

  /// Fill custom amounts with an equal split of [totalCents].
  void distributeAmountsEvenly(int totalCents) {
    final shares = SplitCalculator.equal(totalCents, orderedParticipants);
    for (final e in shares.entries) {
      amountControllers[e.key]!.text = Money.toInput(e.value);
    }
  }

  Map<String, double> get percents => {
    for (final id in orderedParticipants)
      id: double.tryParse(percentControllers[id]!.text.trim()) ?? 0,
  };

  /// Computes the shares for [totalCents] using the current settings.
  Map<String, int> sharesFor(int totalCents) {
    final ids = orderedParticipants;
    return switch (method) {
      SplitMethod.equal => SplitCalculator.equal(totalCents, ids),
      SplitMethod.custom => {
        for (final id in ids) id: Money.parse(amountControllers[id]!.text) ?? 0,
      },
      SplitMethod.percentage => SplitCalculator.percentage(
        totalCents,
        percents,
      ),
    };
  }

  /// Error message, or null when the split is valid for [totalCents].
  String? validate(int totalCents) {
    if (participants.isEmpty) return 'Select at least one participant';
    if (method == SplitMethod.percentage) {
      final err = SplitCalculator.validatePercent(percents);
      if (err != null) return err;
    }
    return SplitCalculator.validate(totalCents, sharesFor(totalCents));
  }

  @override
  void dispose() {
    for (final c in [
      ...amountControllers.values,
      ...percentControllers.values,
    ]) {
      c.dispose();
    }
    super.dispose();
  }
}

/// UI for choosing participants and how the expense is split.
class SplitEditor extends ConsumerWidget {
  const SplitEditor({
    super.key,
    required this.controller,
    required this.memberIds,
    required this.totalCents,
    required this.payerId,
    this.showErrors = false,
  });

  final SplitController controller;
  final List<String> memberIds;
  final int totalCents;
  final String payerId;
  final bool showErrors;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    return ListenableBuilder(
      listenable: controller,
      builder: (context, _) {
        final shares = controller.sharesFor(totalCents);
        final error = controller.validate(totalCents);
        final assigned = SplitCalculator.sum(shares);
        final allSelected = controller.participants.length == memberIds.length;

        return Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            FieldLabel(
              'Split between',
              trailing: TextButton(
                onPressed: () => controller.selectAll(!allSelected),
                child: Text(allSelected ? 'Clear' : 'Select all'),
              ),
            ),
            SizedBox(
              width: double.infinity,
              child: SegmentedButton<SplitMethod>(
                segments: [
                  for (final m in SplitMethod.values)
                    ButtonSegment(
                      value: m,
                      label: Text(m.label),
                      icon: Icon(switch (m) {
                        SplitMethod.equal => LucideIcons.equal,
                        SplitMethod.custom => LucideIcons.hash,
                        SplitMethod.percentage => LucideIcons.percent,
                      }, size: 16),
                    ),
                ],
                selected: {controller.method},
                showSelectedIcon: false,
                onSelectionChanged: (s) {
                  controller.setMethod(s.first);
                  if (s.first == SplitMethod.percentage &&
                      controller.percents.values.every((v) => v == 0)) {
                    controller.distributePercentEvenly();
                  }
                  if (s.first == SplitMethod.custom &&
                      controller
                          .sharesFor(totalCents)
                          .values
                          .every((v) => v == 0)) {
                    controller.distributeAmountsEvenly(totalCents);
                  }
                },
              ),
            ),
            const SizedBox(height: 6),
            Text(
              controller.method.description,
              style: context.text.bodySmall?.copyWith(
                color: context.palette.muted,
              ),
            ),
            const SizedBox(height: 10),
            AppCard(
              padding: const EdgeInsets.symmetric(vertical: 4),
              borderColor: showErrors && error != null
                  ? context.colors.error
                  : null,
              child: Column(
                children: [
                  for (final id in memberIds)
                    _ParticipantRow(
                      userId: id,
                      isPayer: id == payerId,
                      selected: controller.participants.contains(id),
                      method: controller.method,
                      shareCents: shares[id] ?? 0,
                      amountController: controller.amountControllers[id]!,
                      percentController: controller.percentControllers[id]!,
                      onToggle: () => controller.toggle(id),
                    ),
                ],
              ),
            ),
            const SizedBox(height: 10),
            _SplitSummary(
              totalCents: totalCents,
              assignedCents: assigned,
              participants: controller.participants.length,
              error: error,
              showError: showErrors || totalCents > 0,
            ),
          ],
        );
      },
    );
  }
}

class _ParticipantRow extends ConsumerWidget {
  const _ParticipantRow({
    required this.userId,
    required this.isPayer,
    required this.selected,
    required this.method,
    required this.shareCents,
    required this.amountController,
    required this.percentController,
    required this.onToggle,
  });

  final String userId;
  final bool isPayer;
  final bool selected;
  final SplitMethod method;
  final int shareCents;
  final TextEditingController amountController;
  final TextEditingController percentController;
  final VoidCallback onToggle;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final user = ref.watch(userByIdProvider(userId));
    final me = ref.watch(currentUserIdProvider);
    final name = userId == me ? 'You' : (user?.name ?? 'Unknown');

    Widget trailing;
    if (!selected) {
      trailing = Text(
        'Not included',
        style: context.text.labelMedium?.copyWith(color: context.palette.muted),
      );
    } else if (method == SplitMethod.equal) {
      trailing = Text(
        Money.format(shareCents),
        style: context.text.titleSmall?.copyWith(fontWeight: FontWeight.w800),
      );
    } else {
      final isPercent = method == SplitMethod.percentage;
      trailing = SizedBox(
        width: isPercent ? 92 : 110,
        child: TextField(
          controller: isPercent ? percentController : amountController,
          keyboardType: const TextInputType.numberWithOptions(decimal: true),
          textAlign: TextAlign.end,
          style: context.text.titleSmall,
          decoration: InputDecoration(
            isDense: true,
            contentPadding: const EdgeInsets.symmetric(
              horizontal: 10,
              vertical: 10,
            ),
            prefixText: isPercent ? null : '৳ ',
            suffixText: isPercent ? '%' : null,
            hintText: '0',
          ),
        ),
      );
    }

    return InkWell(
      onTap: onToggle,
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
        child: Row(
          children: [
            Checkbox(value: selected, onChanged: (_) => onToggle()),
            UserAvatar(user: user, size: 34),
            const SizedBox(width: 10),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    name,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: context.text.titleSmall,
                  ),
                  if (isPayer || (selected && method == SplitMethod.percentage))
                    Text(
                      [
                        if (isPayer) 'Paid',
                        if (selected && method == SplitMethod.percentage)
                          Money.format(shareCents),
                      ].join(' · '),
                      style: context.text.labelSmall?.copyWith(
                        color: isPayer
                            ? context.colors.primary
                            : context.palette.muted,
                      ),
                    ),
                ],
              ),
            ),
            const SizedBox(width: 8),
            trailing,
            const SizedBox(width: 8),
          ],
        ),
      ),
    );
  }
}

class _SplitSummary extends StatelessWidget {
  const _SplitSummary({
    required this.totalCents,
    required this.assignedCents,
    required this.participants,
    required this.error,
    required this.showError,
  });

  final int totalCents;
  final int assignedCents;
  final int participants;
  final String? error;
  final bool showError;

  @override
  Widget build(BuildContext context) {
    final ok = error == null;
    final color = ok ? context.palette.positive : context.palette.negative;
    final bg = ok
        ? context.palette.positiveContainer
        : context.palette.negativeContainer;
    if (!showError && !ok) return const SizedBox.shrink();
    return Container(
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: bg,
        borderRadius: BorderRadius.circular(AppRadius.md),
      ),
      child: Row(
        children: [
          Icon(
            ok ? LucideIcons.circleCheck : LucideIcons.circleAlert,
            color: color,
            size: 18,
          ),
          const SizedBox(width: 10),
          Expanded(
            child: Text(
              ok
                  ? 'Balanced: ${Money.format(assignedCents)} split between '
                        '$participants ${participants == 1 ? 'person' : 'people'}'
                  : error!,
              style: context.text.bodyMedium?.copyWith(
                color: color,
                fontWeight: FontWeight.w600,
              ),
            ),
          ),
          if (!ok && totalCents > 0)
            Text(
              '${Money.format(assignedCents)} / ${Money.format(totalCents)}',
              style: context.text.labelMedium?.copyWith(color: color),
            ),
        ],
      ),
    );
  }
}
