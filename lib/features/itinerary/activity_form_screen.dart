import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:material_ui/material_ui.dart';

import '../../core/config/app_config.dart';

import '../../app/not_found_screen.dart';
import '../../core/theme/app_colors.dart';
import '../../core/utils/formatters.dart';
import '../../core/utils/validators.dart';
import '../../core/widgets/common.dart';
import '../../core/widgets/feedback.dart';
import '../../core/widgets/visuals.dart';
import '../../core/widgets/form_scroll_view.dart';
import '../../data/models/itinerary_item.dart';
import '../../data/backend/backend.dart';
import '../../data/repositories/selectors.dart';

/// Add a new itinerary activity, or edit one when [itemId] is given.
class ActivityFormScreen extends ConsumerStatefulWidget {
  const ActivityFormScreen({
    super.key,
    required this.tripId,
    this.itemId,
    this.initialDate,
  });

  final String tripId;
  final String? itemId;
  final DateTime? initialDate;

  @override
  ConsumerState<ActivityFormScreen> createState() => _ActivityFormScreenState();
}

class _ActivityFormScreenState extends ConsumerState<ActivityFormScreen> {
  final _formKey = GlobalKey<FormState>();
  late final ItineraryItem? _existing = widget.itemId == null
      ? null
      : ref.read(itineraryItemProvider(widget.itemId!));
  late final _trip = ref.read(tripByIdProvider(widget.tripId));

  late final _title = TextEditingController(text: _existing?.title);
  late final _location = TextEditingController(text: _existing?.location);
  late final _notes = TextEditingController(text: _existing?.notes);
  late final _cost = TextEditingController(
    text: (_existing?.estimatedCostCents ?? 0) == 0
        ? ''
        : Money.toInput(_existing!.estimatedCostCents),
  );

  late DateTime _date = Dates.dateOnly(
    _existing?.startsAt ?? widget.initialDate ?? _defaultDate(),
  );
  late TimeOfDay _startTime = _existing == null
      ? const TimeOfDay(hour: 9, minute: 0)
      : TimeOfDay.fromDateTime(_existing.startsAt);
  late TimeOfDay? _endTime = _existing?.endsAt == null
      ? null
      : TimeOfDay.fromDateTime(_existing!.endsAt!);
  late ActivityType _type = _existing?.type ?? ActivityType.sightseeing;
  bool _saving = false;
  String? _timeError;

  bool get _isEdit => _existing != null;

  DateTime _defaultDate() {
    final t = _trip;
    if (t == null) return Dates.today();
    final today = Dates.today();
    if (!today.isBefore(t.startDate) && !today.isAfter(t.endDate)) return today;
    return t.startDate;
  }

  @override
  void dispose() {
    _title.dispose();
    _location.dispose();
    _notes.dispose();
    _cost.dispose();
    super.dispose();
  }

  DateTime _combine(TimeOfDay t) =>
      DateTime(_date.year, _date.month, _date.day, t.hour, t.minute);

  Future<void> _pickDate() async {
    final t = _trip!;
    final picked = await showDatePicker(
      context: context,
      initialDate: _date,
      firstDate: t.startDate.subtract(const Duration(days: 30)),
      lastDate: t.endDate.add(const Duration(days: 30)),
      helpText: 'Activity date',
    );
    if (picked != null) setState(() => _date = picked);
  }

  Future<void> _pickTime({required bool start}) async {
    final picked = await showTimePicker(
      context: context,
      initialTime: start
          ? _startTime
          : (_endTime ??
                TimeOfDay(
                  hour: (_startTime.hour + 1) % 24,
                  minute: _startTime.minute,
                )),
    );
    if (picked == null) return;
    setState(() {
      if (start) {
        _startTime = picked;
      } else {
        _endTime = picked;
      }
      _timeError = null;
    });
  }

  Future<void> _save() async {
    FocusScope.of(context).unfocus();
    final valid = _formKey.currentState!.validate();
    final start = _combine(_startTime);
    final end = _endTime == null ? null : _combine(_endTime!);
    if (end != null && !end.isAfter(start)) {
      setState(() => _timeError = 'End time must be after the start time');
      return;
    }
    if (!valid || _saving) return;
    setState(() => _saving = true);

    final backend = ref.read(backendProvider);
    final cost = Money.parse(_cost.text) ?? 0;
    try {
      if (_isEdit) {
        await backend.updateActivity(
          _existing!.copyWith(
            title: _title.text.trim(),
            location: _location.text.trim(),
            startsAt: start,
            endsAt: end,
            clearEndsAt: end == null,
            notes: _notes.text.trim(),
            estimatedCostCents: cost,
            type: _type,
          ),
        );
        if (!mounted) return;
        showSuccess(context, savedMessage(backend, 'Activity updated'));
      } else {
        await backend.addActivity(
          tripId: widget.tripId,
          title: _title.text.trim(),
          location: _location.text.trim(),
          startsAt: start,
          endsAt: end,
          type: _type,
          notes: _notes.text.trim(),
          estimatedCostCents: cost,
        );
        if (!mounted) return;
        showSuccess(context, 'Activity added to the itinerary');
      }
      context.pop();
    } on BackendFailure catch (e) {
      if (!mounted) return;
      setState(() => _saving = false);
      showError(context, e.message);
    }
  }

  @override
  Widget build(BuildContext context) {
    final trip = _trip;
    if (trip == null || (widget.itemId != null && _existing == null)) {
      return const NotFoundScreen(title: 'Activity not found');
    }
    final dayNumber = trip.dayNumberOf(_date);

    return Scaffold(
      appBar: AppBar(
        title: Text(_isEdit ? 'Edit activity' : 'Add activity'),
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
          padding: const EdgeInsets.fromLTRB(20, 4, 20, 24),
          children: [
            const FieldLabel('Type'),
            Wrap(
              spacing: 8,
              runSpacing: 8,
              children: [
                for (final t in ActivityType.values)
                  ChoiceChip(
                    avatar: Icon(
                      t.visual.icon,
                      size: 16,
                      color: t == _type ? Colors.white : t.visual.color,
                    ),
                    label: Text(t.label),
                    selected: t == _type,
                    selectedColor: t.visual.color,
                    labelStyle: TextStyle(
                      color: t == _type ? Colors.white : null,
                    ),
                    onSelected: (_) => setState(() => _type = t),
                  ),
              ],
            ),
            const SizedBox(height: 20),
            TextFormField(
              controller: _title,
              textCapitalization: TextCapitalization.sentences,
              validator: (v) => Validators.required(v, 'Activity title'),
              decoration: const InputDecoration(
                labelText: 'Activity title',
                hintText: 'e.g. Sunset at Laboni Point',
                prefixIcon: Icon(LucideIcons.flag, size: 20),
              ),
            ),
            const SizedBox(height: 14),
            TextFormField(
              controller: _location,
              textCapitalization: TextCapitalization.words,
              validator: (v) => Validators.required(v, 'Location'),
              decoration: const InputDecoration(
                labelText: 'Location',
                hintText: 'Place name or address',
                prefixIcon: Icon(LucideIcons.mapPin, size: 20),
              ),
            ),
            const SizedBox(height: 14),
            PickerField(
              label: 'Date',
              icon: LucideIcons.calendarDays,
              value:
                  '${Dates.weekdayLong(_date)}${dayNumber == null ? ' (outside trip dates)' : ' · Day $dayNumber'}',
              onTap: _pickDate,
            ),
            const SizedBox(height: 14),
            Row(
              children: [
                Expanded(
                  child: PickerField(
                    label: 'Starts',
                    icon: LucideIcons.clock,
                    value: _startTime.format(context),
                    onTap: () => _pickTime(start: true),
                  ),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: PickerField(
                    label: 'Ends (optional)',
                    icon: LucideIcons.clock3,
                    value: _endTime?.format(context),
                    placeholder: 'Add',
                    errorText: _timeError,
                    onTap: () => _pickTime(start: false),
                  ),
                ),
              ],
            ),
            if (_endTime != null)
              Align(
                alignment: Alignment.centerRight,
                child: TextButton(
                  onPressed: () => setState(() {
                    _endTime = null;
                    _timeError = null;
                  }),
                  child: const Text('Remove end time'),
                ),
              ),
            const SizedBox(height: 14),
            TextFormField(
              controller: _cost,
              keyboardType: const TextInputType.numberWithOptions(
                decimal: true,
              ),
              validator: Validators.optionalAmount,
              decoration: const InputDecoration(
                labelText: 'Estimated cost (optional)',
                prefixText: '৳ ',
                prefixIcon: Icon(LucideIcons.wallet, size: 20),
                helperText: 'For planning only. Add real costs as expenses.',
              ),
            ),
            const SizedBox(height: 14),
            TextFormField(
              controller: _notes,
              maxLines: 4,
              maxLength: 400,
              textCapitalization: TextCapitalization.sentences,
              decoration: const InputDecoration(
                labelText: 'Notes (optional)',
                hintText: 'Meeting point, what to bring, booking reference...',
                alignLabelWithHint: true,
              ),
            ),
            const SizedBox(height: 16),
            LoadingButton(
              label: _isEdit ? 'Save changes' : 'Add to itinerary',
              icon: _isEdit ? LucideIcons.check : LucideIcons.calendarPlus,
              loading: _saving,
              onPressed: _save,
            ),
            if (ref.isDemo) ...[
              const SizedBox(height: 8),
              Text(
                'Saved only on this device in demo mode.',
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
