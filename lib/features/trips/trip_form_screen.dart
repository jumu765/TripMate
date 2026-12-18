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
import '../../core/utils/validators.dart';
import '../../core/widgets/common.dart';
import '../../core/widgets/feedback.dart';
import '../../core/widgets/trip_cover.dart';
import '../../core/widgets/visuals.dart';
import '../../core/widgets/form_scroll_view.dart';
import '../../data/models/trip.dart';
import '../../data/backend/backend.dart';
import '../../data/repositories/selectors.dart';
import 'widgets/audience_editor.dart';

/// Create a new trip, or edit an existing one when [tripId] is given.
class TripFormScreen extends ConsumerStatefulWidget {
  const TripFormScreen({
    super.key,
    this.tripId,
    this.initialDestination,
    this.initialCategory,
    this.initialBudgetCents,
  });
  final String? tripId;

  /// Pre-filled for a new trip, e.g. from a featured destination.
  final String? initialDestination;
  final TripCategory? initialCategory;

  /// Pre-fills the budget of a new trip (e.g. from the budget estimator).
  final int? initialBudgetCents;

  @override
  ConsumerState<TripFormScreen> createState() => _TripFormScreenState();
}

class _TripFormScreenState extends ConsumerState<TripFormScreen> {
  final _formKey = GlobalKey<FormState>();
  late final Trip? _existing = widget.tripId == null
      ? null
      : ref.read(tripByIdProvider(widget.tripId!));

  late final _title = TextEditingController(text: _existing?.title);
  late final _destination = TextEditingController(
    text: _existing?.destination ?? widget.initialDestination,
  );
  late final _description = TextEditingController(text: _existing?.description);
  late final _budget = TextEditingController(
    text: _existing != null
        ? Money.toInput(_existing.budgetCents)
        : (widget.initialBudgetCents ?? 0) > 0
        ? Money.toInput(widget.initialBudgetCents!)
        : '',
  );

  late DateTime? _start = _existing?.startDate;
  late DateTime? _end = _existing?.endDate;
  late TripCategory _category =
      _existing?.category ?? widget.initialCategory ?? TripCategory.beach;
  late TripVisibility _visibility =
      _existing?.visibility ?? TripVisibility.private;

  /// Emails chosen for a new Custom tour; saved after it is created.
  List<String> _pendingAudience = const [];
  late int _coverStyle = _existing?.coverStyle ?? 0;
  late String? _coverPath = _existing?.coverImagePath;
  late int _maxMembers = _existing?.maxMembers ?? 10;

  bool _dirty = false;
  bool _saving = false;
  bool _submitted = false;

  bool get _isEdit => _existing != null;

  @override
  void dispose() {
    _title.dispose();
    _destination.dispose();
    _description.dispose();
    _budget.dispose();
    super.dispose();
  }

  void _markDirty() {
    if (!_dirty) setState(() => _dirty = true);
  }

  Future<void> _pickDates() async {
    final today = Dates.today();
    final first = _isEdit && _start!.isBefore(today) ? _start! : today;
    final range = await showDateRangePicker(
      context: context,
      firstDate: first.subtract(const Duration(days: 365)),
      lastDate: today.add(const Duration(days: 730)),
      initialDateRange: _start == null
          ? null
          : DateTimeRange(start: _start!, end: _end ?? _start!),
      helpText: 'Select trip dates',
    );
    if (range == null) return;
    setState(() {
      _start = range.start;
      _end = range.end;
      _dirty = true;
    });
  }

  Future<void> _pickCoverPhoto() async {
    final result = await pickImageWithSheet(
      context,
      title: 'Cover photo',
      canRemove: _coverPath != null,
    );
    switch (result) {
      case ImagePicked(:final path):
        setState(() {
          _coverPath = path;
          _dirty = true;
        });
      case ImageRemoved():
        setState(() {
          _coverPath = null;
          _dirty = true;
        });
      case null:
        break;
    }
  }

  String? get _dateError {
    if (!_submitted) return null;
    if (_start == null || _end == null) return 'Choose the trip dates';
    if (_end!.isBefore(_start!)) return 'End date must be after start date';
    if (!_isEdit && _end!.isBefore(Dates.today())) {
      return 'New trips cannot end in the past';
    }
    return null;
  }

  Future<void> _save() async {
    FocusScope.of(context).unfocus();
    setState(() => _submitted = true);
    final valid = _formKey.currentState!.validate();
    if (!valid || _dateError != null) {
      showError(context, 'Please fix the highlighted fields');
      return;
    }
    if (_saving) return;
    setState(() => _saving = true);

    final backend = ref.read(backendProvider);
    final budget = Money.parse(_budget.text) ?? 0;
    try {
      if (_isEdit) {
        await backend.updateTrip(
          _existing!.copyWith(
            title: _title.text.trim(),
            destination: _destination.text.trim(),
            description: _description.text.trim(),
            startDate: _start,
            endDate: _end,
            budgetCents: budget,
            visibility: _visibility,
            category: _category,
            coverStyle: _coverStyle,
            coverImagePath: _coverPath,
            clearCoverImage: _coverPath == null,
            maxMembers: _maxMembers,
          ),
        );
        if (!mounted) return;
        _dirty = false;
        showSuccess(context, savedMessage(backend, 'Trip updated'));
        context.pop();
      } else {
        final id = await backend.createTrip(
          title: _title.text.trim(),
          destination: _destination.text.trim(),
          description: _description.text.trim(),
          startDate: _start!,
          endDate: _end!,
          budgetCents: budget,
          visibility: _visibility,
          category: _category,
          coverStyle: _coverStyle,
          coverImagePath: _coverPath,
          maxMembers: _maxMembers,
        );
        // People chosen for a Custom tour. The tour already exists, so a
        // failure here is reported without losing it.
        final failed = <String>[];
        if (_visibility == TripVisibility.custom) {
          for (final email in _pendingAudience) {
            try {
              await backend.addAudience(id, email);
            } on BackendFailure {
              failed.add(email);
            }
          }
        }
        if (!mounted) return;
        _dirty = false;
        if (failed.isEmpty) {
          showSuccess(context, savedMessage(backend, 'Trip created'));
        } else {
          showError(
            context,
            'Trip created, but these people could not be added: '
            '${failed.join(', ')}. Add them from the trip settings.',
          );
        }
        context.pushReplacement(AppRoutes.trip(id));
      }
    } on PartialFailure catch (e) {
      if (!mounted) return;
      _dirty = false;
      showError(context, e.message);
      context.pushReplacement(AppRoutes.trip(e.id));
    } on BackendFailure catch (e) {
      if (!mounted) return;
      setState(() => _saving = false);
      showError(context, e.message);
    }
  }

  Future<bool> _confirmDiscard() async {
    if (!_dirty) return true;
    return showConfirmDialog(
      context,
      title: 'Discard changes?',
      message: 'Your changes to this trip have not been saved.',
      confirmLabel: 'Discard',
      cancelLabel: 'Keep editing',
      destructive: true,
    );
  }

  @override
  Widget build(BuildContext context) {
    if (widget.tripId != null && _existing == null) {
      return const NotFoundScreen(title: 'Trip not found');
    }
    final previewTrip = Trip(
      id: 'preview',
      title: _title.text.isEmpty ? 'Your trip title' : _title.text,
      destination: _destination.text,
      description: '',
      ownerId: '',
      startDate: _start ?? Dates.today(),
      endDate: _end ?? Dates.today(),
      budgetCents: 0,
      visibility: _visibility,
      category: _category,
      coverStyle: _coverStyle,
      coverImagePath: _coverPath,
      createdAt: DateTime.now(),
    );

    return PopScope(
      canPop: !_dirty,
      onPopInvokedWithResult: (didPop, _) async {
        if (didPop) return;
        if (await _confirmDiscard() && context.mounted) {
          setState(() => _dirty = false);
          context.pop();
        }
      },
      child: Scaffold(
        appBar: AppBar(
          title: Text(_isEdit ? 'Edit trip' : 'Create a trip'),
          leading: IconButton(
            tooltip: 'Close',
            icon: const Icon(LucideIcons.x),
            onPressed: () => Navigator.of(context).maybePop(),
          ),
        ),
        body: Form(
          key: _formKey,
          onChanged: _markDirty,
          child: FormScrollView(
            keyboardDismissBehavior: ScrollViewKeyboardDismissBehavior.onDrag,
            padding: const EdgeInsets.fromLTRB(20, 4, 20, 24),
            children: [
              // ---- Cover ----
              TripCover(
                trip: previewTrip,
                height: 150,
                borderRadius: BorderRadius.circular(AppRadius.lg),
                child: Padding(
                  padding: const EdgeInsets.all(14),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Align(
                        alignment: Alignment.topRight,
                        child: FilledButton.tonalIcon(
                          style: FilledButton.styleFrom(
                            minimumSize: const Size(0, 36),
                            padding: const EdgeInsets.symmetric(horizontal: 12),
                          ),
                          onPressed: _pickCoverPhoto,
                          icon: const Icon(LucideIcons.imagePlus, size: 16),
                          label: Text(
                            _coverPath == null ? 'Add photo' : 'Change photo',
                          ),
                        ),
                      ),
                      const Spacer(),
                      Text(
                        previewTrip.title,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: context.text.titleLarge?.copyWith(
                          color: Colors.white,
                        ),
                      ),
                    ],
                  ),
                ),
              ),
              if (_coverPath == null) ...[
                const SizedBox(height: 10),
                SizedBox(
                  height: 40,
                  child: ListView.separated(
                    scrollDirection: Axis.horizontal,
                    itemCount: AppColors.coverGradients.length,
                    separatorBuilder: (_, _) => const SizedBox(width: 8),
                    itemBuilder: (context, i) {
                      final selected = i == _coverStyle;
                      return Semantics(
                        label: 'Cover colour ${i + 1}',
                        selected: selected,
                        button: true,
                        child: GestureDetector(
                          onTap: () => setState(() {
                            _coverStyle = i;
                            _dirty = true;
                          }),
                          child: Container(
                            width: 40,
                            decoration: BoxDecoration(
                              shape: BoxShape.circle,
                              gradient: LinearGradient(
                                colors: AppColors.coverGradients[i],
                              ),
                              border: Border.all(
                                color: selected
                                    ? context.colors.onSurface
                                    : Colors.transparent,
                                width: 2.5,
                              ),
                            ),
                            child: selected
                                ? const Icon(
                                    LucideIcons.check,
                                    color: Colors.white,
                                    size: 18,
                                  )
                                : null,
                          ),
                        ),
                      );
                    },
                  ),
                ),
              ],
              const SizedBox(height: 20),

              // ---- Basics ----
              TextFormField(
                controller: _title,
                textCapitalization: TextCapitalization.words,
                maxLength: 60,
                onChanged: (_) => setState(() {}),
                validator: (v) {
                  if (v == null || v.trim().isEmpty) {
                    return 'Trip title is required';
                  }
                  if (v.trim().length < 3) return 'Title is too short';
                  return null;
                },
                decoration: const InputDecoration(
                  labelText: 'Trip title',
                  hintText: "e.g. Cox's Bazar Beach Escape",
                  prefixIcon: Icon(LucideIcons.flag, size: 20),
                ),
              ),
              const SizedBox(height: 6),
              TextFormField(
                controller: _destination,
                textCapitalization: TextCapitalization.words,
                validator: (v) => Validators.required(v, 'Destination'),
                decoration: const InputDecoration(
                  labelText: 'Destination',
                  hintText: 'City, district or country',
                  prefixIcon: Icon(LucideIcons.mapPin, size: 20),
                ),
              ),
              const SizedBox(height: 14),
              PickerField(
                label: 'Trip dates',
                icon: LucideIcons.calendarDays,
                value: _start == null
                    ? null
                    : '${Dates.range(_start!, _end ?? _start!)} · '
                          '${(_end ?? _start!).difference(_start!).inDays + 1} days',
                placeholder: 'Choose start and end dates',
                errorText: _dateError,
                onTap: _pickDates,
              ),
              const SizedBox(height: 20),

              const FieldLabel('Trip type'),
              Wrap(
                spacing: 8,
                runSpacing: 8,
                children: [
                  for (final c in TripCategory.values)
                    ChoiceChip(
                      avatar: Icon(
                        c.icon,
                        size: 16,
                        color: c == _category
                            ? context.colors.onPrimary
                            : context.palette.muted,
                      ),
                      label: Text(c.label),
                      selected: c == _category,
                      selectedColor: context.colors.primary,
                      labelStyle: TextStyle(
                        color: c == _category ? context.colors.onPrimary : null,
                      ),
                      onSelected: (_) => setState(() {
                        _category = c;
                        _dirty = true;
                      }),
                    ),
                ],
              ),
              const SizedBox(height: 20),
              TextFormField(
                controller: _description,
                maxLines: 4,
                maxLength: 500,
                textCapitalization: TextCapitalization.sentences,
                decoration: const InputDecoration(
                  labelText: 'Description',
                  hintText: 'What is the plan? What should people expect?',
                  alignLabelWithHint: true,
                ),
              ),
              const SizedBox(height: 6),
              TextFormField(
                controller: _budget,
                keyboardType: const TextInputType.numberWithOptions(
                  decimal: true,
                ),
                validator: Validators.optionalAmount,
                decoration: const InputDecoration(
                  labelText: 'Estimated total budget (optional)',
                  prefixText: '৳ ',
                  prefixIcon: Icon(LucideIcons.wallet, size: 20),
                  helperText: 'For the whole group, in BDT',
                ),
              ),
              const SizedBox(height: 20),

              // ---- Group size ----
              const FieldLabel('Maximum group size'),
              AppCard(
                padding: const EdgeInsets.symmetric(
                  horizontal: 12,
                  vertical: 6,
                ),
                child: Row(
                  children: [
                    Icon(LucideIcons.users, color: context.palette.muted),
                    const SizedBox(width: 12),
                    Expanded(
                      child: Text(
                        '$_maxMembers people',
                        style: context.text.titleSmall,
                      ),
                    ),
                    IconButton.outlined(
                      tooltip: 'Fewer people',
                      onPressed: _maxMembers > 2
                          ? () => setState(() {
                              _maxMembers--;
                              _dirty = true;
                            })
                          : null,
                      icon: const Icon(LucideIcons.minus, size: 18),
                    ),
                    const SizedBox(width: 6),
                    IconButton.outlined(
                      tooltip: 'More people',
                      onPressed: _maxMembers < 50
                          ? () => setState(() {
                              _maxMembers++;
                              _dirty = true;
                            })
                          : null,
                      icon: const Icon(LucideIcons.plus, size: 18),
                    ),
                  ],
                ),
              ),
              const SizedBox(height: 20),

              // ---- Visibility ----
              const FieldLabel('Who can see this trip?'),
              for (final v in TripVisibility.values) ...[
                _VisibilityOption(
                  visibility: v,
                  selected: v == _visibility,
                  onTap: () => setState(() {
                    _visibility = v;
                    _dirty = true;
                  }),
                ),
                const SizedBox(height: 8),
              ],
              if (_visibility == TripVisibility.custom) ...[
                const SizedBox(height: 4),
                AudienceEditor(
                  tripId: _existing?.id,
                  pending: _pendingAudience,
                  onPendingChanged: (list) => setState(() {
                    _pendingAudience = list;
                    _dirty = true;
                  }),
                ),
                const SizedBox(height: 8),
              ],
              const SizedBox(height: 16),
              LoadingButton(
                label: _isEdit ? 'Save changes' : 'Create trip',
                icon: _isEdit ? LucideIcons.check : LucideIcons.plus,
                loading: _saving,
                onPressed: _save,
              ),
              if (ref.isDemo) ...[
                const SizedBox(height: 8),
                Text(
                  'Demo mode: the trip is saved only on this device.',
                  textAlign: TextAlign.center,
                  style: context.text.bodySmall?.copyWith(
                    color: context.palette.muted,
                  ),
                ),
              ],
            ],
          ),
        ),
      ),
    );
  }
}

class _VisibilityOption extends StatelessWidget {
  const _VisibilityOption({
    required this.visibility,
    required this.selected,
    required this.onTap,
  });

  final TripVisibility visibility;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final icon = visibility.icon;
    return Semantics(
      selected: selected,
      button: true,
      child: AppCard(
        key: Key('visibility-option-${visibility.name}'),
        onTap: onTap,
        padding: const EdgeInsets.all(14),
        borderColor: selected ? context.colors.primary : null,
        color: selected ? context.colors.primary.withValues(alpha: 0.06) : null,
        child: Row(
          children: [
            IconBox(
              icon: icon,
              color: selected ? context.colors.primary : context.palette.muted,
              size: 40,
            ),
            const SizedBox(width: 12),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(visibility.label, style: context.text.titleSmall),
                  Text(
                    visibility.description,
                    style: context.text.bodySmall?.copyWith(
                      color: context.palette.muted,
                    ),
                  ),
                ],
              ),
            ),
            Icon(
              selected ? LucideIcons.circleCheck : LucideIcons.circle,
              color: selected
                  ? context.colors.primary
                  : context.colors.outlineVariant,
            ),
          ],
        ),
      ),
    );
  }
}
