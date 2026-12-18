import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:material_ui/material_ui.dart';

import '../../core/config/app_config.dart';

import '../../app/not_found_screen.dart';
import '../../app/routes.dart';
import '../../core/services/image_service.dart';
import '../../core/theme/app_colors.dart';
import '../../core/theme/app_theme.dart';
import '../../core/utils/formatters.dart';
import '../../core/utils/image_source.dart';
import '../../core/utils/validators.dart';
import '../../core/widgets/common.dart';
import '../../core/widgets/feedback.dart';
import '../../core/widgets/states.dart';
import '../../core/widgets/user_avatar.dart';
import '../../core/widgets/visuals.dart';
import '../../core/widgets/form_scroll_view.dart';
import '../../data/models/expense.dart';
import '../../data/models/trip.dart';
import '../../data/backend/backend.dart';
import '../../data/repositories/selectors.dart';
import 'widgets/split_editor.dart';

/// Add an expense (optionally for a given trip) or edit one ([expenseId]).
class ExpenseFormScreen extends ConsumerStatefulWidget {
  const ExpenseFormScreen({super.key, this.tripId, this.expenseId});

  final String? tripId;
  final String? expenseId;

  @override
  ConsumerState<ExpenseFormScreen> createState() => _ExpenseFormScreenState();
}

class _ExpenseFormScreenState extends ConsumerState<ExpenseFormScreen> {
  final _formKey = GlobalKey<FormState>();
  late final Expense? _existing = widget.expenseId == null
      ? null
      : ref.read(expenseByIdProvider(widget.expenseId!));

  late String? _tripId = _existing?.tripId ?? widget.tripId ?? _defaultTrip();
  late final _title = TextEditingController(text: _existing?.title);
  late final _amount = TextEditingController(
    text: _existing == null ? '' : Money.toInput(_existing.amountCents),
  );
  late final _notes = TextEditingController(text: _existing?.notes);
  late ExpenseCategory _category = _existing?.category ?? ExpenseCategory.food;
  late String _paidBy = _existing?.paidBy ?? ref.read(currentUserIdProvider);
  late DateTime _date = _existing?.date ?? DateTime.now();
  late String? _receiptPath = _existing?.receiptPath;
  late bool _mockReceipt = _existing?.hasMockReceipt ?? false;

  SplitController? _split;
  String? _splitTripId;
  bool _saving = false;
  bool _submitted = false;

  bool get _isEdit => _existing != null;

  String? _defaultTrip() {
    final trips = _eligibleTrips();
    if (trips.isEmpty) return null;
    return (trips.where((t) => t.status == TripStatus.ongoing).firstOrNull ??
            trips.first)
        .id;
  }

  List<Trip> _eligibleTrips() => ref
      .read(myTripsProvider)
      .where((t) => !t.isArchived && t.status != TripStatus.cancelled)
      .toList();

  /// (Re)builds the split controller when the trip changes.
  SplitController _splitFor(String tripId, List<String> memberIds) {
    if (_split != null && _splitTripId == tripId) return _split!;
    _split?.dispose();
    _splitTripId = tripId;
    final e = _existing;
    _split = SplitController(
      memberIds: memberIds,
      participants: e != null && e.tripId == tripId
          ? e.shares.keys.toSet()
          : null,
      method: e?.splitMethod ?? SplitMethod.equal,
      initialShares: e?.shares,
      initialTotal: e?.amountCents ?? 0,
    );
    if (!memberIds.contains(_paidBy)) _paidBy = memberIds.first;
    return _split!;
  }

  @override
  void dispose() {
    _title.dispose();
    _amount.dispose();
    _notes.dispose();
    _split?.dispose();
    super.dispose();
  }

  Future<void> _pickDate() async {
    final picked = await showDatePicker(
      context: context,
      initialDate: _date,
      firstDate: DateTime(2020),
      lastDate: Dates.today().add(const Duration(days: 365)),
    );
    if (picked != null) {
      setState(
        () => _date = DateTime(
          picked.year,
          picked.month,
          picked.day,
          _date.hour,
          _date.minute,
        ),
      );
    }
  }

  Future<void> _pickReceipt() async {
    final result = await pickImageWithSheet(
      context,
      title: 'Receipt photo',
      canRemove: _receiptPath != null || _mockReceipt,
    );
    switch (result) {
      case ImagePicked(:final path):
        setState(() {
          _receiptPath = path;
          _mockReceipt = false;
        });
      case ImageRemoved():
        setState(() {
          _receiptPath = null;
          _mockReceipt = false;
        });
      case null:
        break;
    }
  }

  Future<void> _save() async {
    FocusScope.of(context).unfocus();
    setState(() => _submitted = true);
    if (_tripId == null) return;
    final valid = _formKey.currentState!.validate();
    final total = Money.parse(_amount.text) ?? 0;
    final splitError = _split?.validate(total);
    if (!valid || splitError != null) {
      showError(context, splitError ?? 'Please fix the highlighted fields');
      return;
    }
    if (_saving) return;
    setState(() => _saving = true);

    final shares = _split!.sharesFor(total);
    final percents = _split!.method == SplitMethod.percentage
        ? _split!.percents
        : const <String, double>{};
    final backend = ref.read(backendProvider);
    try {
      if (_isEdit) {
        await backend.updateExpense(
          _existing!.copyWith(
            title: _title.text.trim(),
            amountCents: total,
            category: _category,
            paidBy: _paidBy,
            date: _date,
            splitMethod: _split!.method,
            shares: shares,
            notes: _notes.text.trim(),
            receiptPath: _receiptPath,
            clearReceipt: _receiptPath == null && !_mockReceipt,
          ),
          percents: percents,
        );
        if (!mounted) return;
        showSuccess(context, 'Expense updated. Balances recalculated.');
        context.pop();
      } else {
        final id = await backend.createExpense(
          tripId: _tripId!,
          title: _title.text.trim(),
          amountCents: total,
          category: _category,
          paidBy: _paidBy,
          date: _date,
          splitMethod: _split!.method,
          shares: shares,
          percents: percents,
          notes: _notes.text.trim(),
          receiptPath: _receiptPath,
        );
        if (!mounted) return;
        showSuccess(context, savedMessage(backend, 'Expense saved'));
        context.pushReplacement(AppRoutes.expense(id));
      }
    } on PartialFailure catch (e) {
      if (!mounted) return;
      showError(context, e.message);
      context.pushReplacement(AppRoutes.expense(e.id));
    } on BackendFailure catch (e) {
      if (!mounted) return;
      setState(() => _saving = false);
      showError(context, e.message);
    }
  }

  @override
  Widget build(BuildContext context) {
    if (widget.expenseId != null && _existing == null) {
      return const NotFoundScreen(title: 'Expense not found');
    }
    final trips = _eligibleTrips();
    final tripId = _tripId;

    if (tripId == null) {
      return Scaffold(
        appBar: AppBar(title: const Text('Add expense')),
        body: EmptyState(
          icon: LucideIcons.map,
          title: 'No active trips',
          message: 'Expenses belong to a trip. Create or join a trip first.',
          actionLabel: 'Create a trip',
          onAction: () => context.pushReplacement(AppRoutes.createTrip),
        ),
      );
    }

    final memberIds = ref
        .watch(activeMembersProvider(tripId))
        .map((m) => m.userId)
        .toList();
    final split = _splitFor(tripId, memberIds);
    final me = ref.watch(currentUserIdProvider);
    final total = Money.parse(_amount.text) ?? 0;

    return Scaffold(
      appBar: AppBar(
        title: Text(_isEdit ? 'Edit expense' : 'Add expense'),
        leading: IconButton(
          tooltip: 'Close',
          icon: const Icon(LucideIcons.x),
          onPressed: () => context.pop(),
        ),
      ),
      body: Form(
        key: _formKey,
        child: FormScrollView(
          keyboardDismissBehavior: ScrollViewKeyboardDismissBehavior.onDrag,
          padding: const EdgeInsets.fromLTRB(20, 4, 20, 28),
          children: [
            // ---- Trip ----
            if (!_isEdit && widget.tripId == null) ...[
              DropdownButtonFormField<String>(
                initialValue: tripId,
                isExpanded: true,
                decoration: const InputDecoration(
                  labelText: 'Trip',
                  prefixIcon: Icon(LucideIcons.map, size: 20),
                ),
                items: [
                  for (final t in trips)
                    DropdownMenuItem(
                      value: t.id,
                      child: Text(t.title, overflow: TextOverflow.ellipsis),
                    ),
                ],
                onChanged: (v) => setState(() => _tripId = v),
              ),
              const SizedBox(height: 16),
            ] else
              _TripBanner(tripId: tripId),

            // ---- Amount ----
            Container(
              padding: const EdgeInsets.symmetric(vertical: 16),
              alignment: Alignment.center,
              child: SizedBox(
                width: 260,
                child: TextFormField(
                  controller: _amount,
                  autofocus: !_isEdit,
                  keyboardType: const TextInputType.numberWithOptions(
                    decimal: true,
                  ),
                  textAlign: TextAlign.center,
                  onChanged: (_) => setState(() {}),
                  validator: Validators.amount,
                  style: context.text.displaySmall,
                  decoration: InputDecoration(
                    prefixText: '৳ ',
                    prefixStyle: context.text.headlineMedium?.copyWith(
                      color: context.palette.muted,
                    ),
                    hintText: '0',
                    filled: false,
                    border: InputBorder.none,
                    enabledBorder: InputBorder.none,
                    focusedBorder: InputBorder.none,
                    contentPadding: EdgeInsets.zero,
                  ),
                ),
              ),
            ),
            TextFormField(
              controller: _title,
              textCapitalization: TextCapitalization.sentences,
              validator: (v) => Validators.required(v, 'Description'),
              decoration: const InputDecoration(
                labelText: 'What was it for?',
                hintText: 'e.g. Seafood dinner at Poushee',
                prefixIcon: Icon(LucideIcons.receiptText, size: 20),
              ),
            ),
            const SizedBox(height: 18),

            // ---- Category ----
            const FieldLabel('Category'),
            Wrap(
              spacing: 8,
              runSpacing: 8,
              children: [
                for (final c in ExpenseCategory.values)
                  ChoiceChip(
                    avatar: Icon(
                      c.visual.icon,
                      size: 16,
                      color: c == _category ? Colors.white : c.visual.color,
                    ),
                    label: Text(c.label),
                    selected: c == _category,
                    selectedColor: c.visual.color,
                    labelStyle: TextStyle(
                      color: c == _category ? Colors.white : null,
                    ),
                    onSelected: (_) => setState(() => _category = c),
                  ),
              ],
            ),
            const SizedBox(height: 18),

            // ---- Payer & date ----
            Row(
              children: [
                Expanded(
                  child: DropdownButtonFormField<String>(
                    key: ValueKey('payer-$tripId'),
                    initialValue: _paidBy,
                    isExpanded: true,
                    decoration: const InputDecoration(labelText: 'Paid by'),
                    items: [
                      for (final id in memberIds)
                        DropdownMenuItem(
                          value: id,
                          child: _PersonLabel(userId: id, isMe: id == me),
                        ),
                    ],
                    onChanged: (v) => setState(() => _paidBy = v ?? _paidBy),
                  ),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: PickerField(
                    label: 'Date',
                    icon: LucideIcons.calendarDays,
                    value: Dates.dayShort(_date),
                    onTap: _pickDate,
                  ),
                ),
              ],
            ),
            const SizedBox(height: 22),

            // ---- Split ----
            SplitEditor(
              controller: split,
              memberIds: memberIds,
              totalCents: total,
              payerId: _paidBy,
              showErrors: _submitted,
            ),
            const SizedBox(height: 22),

            // ---- Receipt ----
            const FieldLabel('Receipt (optional)'),
            _ReceiptPicker(
              path: _receiptPath,
              mock: _mockReceipt,
              onTap: _pickReceipt,
            ),
            const SizedBox(height: 18),
            TextFormField(
              controller: _notes,
              maxLines: 3,
              maxLength: 300,
              textCapitalization: TextCapitalization.sentences,
              decoration: const InputDecoration(
                labelText: 'Notes (optional)',
                alignLabelWithHint: true,
              ),
            ),
            const SizedBox(height: 12),
            LoadingButton(
              label: _isEdit ? 'Save changes' : 'Save expense',
              icon: LucideIcons.check,
              loading: _saving,
              onPressed: _save,
            ),
            if (ref.isDemo) ...[
              const SizedBox(height: 8),
              Text(
                'Demo mode: saved only on this device. Receipts are not '
                'uploaded yet.',
                textAlign: TextAlign.center,
                style: context.text.bodySmall?.copyWith(
                  color: context.palette.muted,
                ),
              ),
            ],
          ],
        ),
      ),
    );
  }
}

class _TripBanner extends ConsumerWidget {
  const _TripBanner({required this.tripId});
  final String tripId;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final trip = ref.watch(tripByIdProvider(tripId));
    if (trip == null) return const SizedBox.shrink();
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
      decoration: BoxDecoration(
        color: context.palette.surfaceAlt,
        borderRadius: BorderRadius.circular(AppRadius.md),
      ),
      child: Row(
        children: [
          Icon(trip.category.icon, size: 18, color: context.colors.primary),
          const SizedBox(width: 10),
          Expanded(
            child: Text(
              trip.title,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: context.text.titleSmall,
            ),
          ),
        ],
      ),
    );
  }
}

class _PersonLabel extends ConsumerWidget {
  const _PersonLabel({required this.userId, required this.isMe});
  final String userId;
  final bool isMe;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final user = ref.watch(userByIdProvider(userId));
    return Row(
      children: [
        UserAvatar(user: user, size: 24),
        const SizedBox(width: 8),
        Expanded(
          child: Text(
            isMe ? 'You' : firstNameOf(user?.name ?? '?'),
            overflow: TextOverflow.ellipsis,
          ),
        ),
      ],
    );
  }
}

class _ReceiptPicker extends StatelessWidget {
  const _ReceiptPicker({
    required this.path,
    required this.mock,
    required this.onTap,
  });

  final String? path;
  final bool mock;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final has = path != null || mock;
    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(AppRadius.md),
      child: Container(
        height: has ? 140 : 84,
        width: double.infinity,
        decoration: BoxDecoration(
          borderRadius: BorderRadius.circular(AppRadius.md),
          border: Border.all(
            color: context.colors.outlineVariant,
            width: 1.5,
            strokeAlign: BorderSide.strokeAlignInside,
          ),
          color: context.palette.surfaceAlt,
        ),
        clipBehavior: Clip.antiAlias,
        child: path != null
            ? Stack(
                fit: StackFit.expand,
                children: [imageFor(path!), const _ReplaceHint()],
              )
            : mock
            ? Stack(
                fit: StackFit.expand,
                children: [
                  Center(
                    child: Column(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Icon(
                          LucideIcons.receiptText,
                          size: 36,
                          color: context.palette.muted,
                        ),
                        const SizedBox(height: 6),
                        Text(
                          'Sample receipt attached',
                          style: context.text.labelMedium,
                        ),
                      ],
                    ),
                  ),
                  const _ReplaceHint(),
                ],
              )
            : Row(
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  Icon(LucideIcons.camera, color: context.colors.primary),
                  const SizedBox(width: 10),
                  Flexible(
                    child: Text(
                      'Add a photo of the receipt',
                      overflow: TextOverflow.ellipsis,
                      style: context.text.labelLarge?.copyWith(
                        color: context.colors.primary,
                      ),
                    ),
                  ),
                ],
              ),
      ),
    );
  }
}

class _ReplaceHint extends StatelessWidget {
  const _ReplaceHint();

  @override
  Widget build(BuildContext context) {
    return Positioned(
      right: 8,
      bottom: 8,
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
        decoration: BoxDecoration(
          color: Colors.black.withValues(alpha: 0.55),
          borderRadius: BorderRadius.circular(AppRadius.pill),
        ),
        child: Text(
          'Tap to change',
          style: context.text.labelSmall?.copyWith(color: Colors.white),
        ),
      ),
    );
  }
}
