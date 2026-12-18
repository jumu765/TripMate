import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:material_ui/material_ui.dart';

import '../../../core/logic/booking_rules.dart';
import '../../../core/theme/app_colors.dart';
import '../../../core/widgets/common.dart';
import '../../../core/widgets/feedback.dart';
import '../../../data/backend/backend.dart';
import '../../../data/repositories/selectors.dart';

/// Chooses the people who can see a Custom tour, by email.
///
/// With [tripId] the list is the saved audience and every change is sent
/// to the server at once. Without it (a tour not created yet) the emails
/// are kept in [pending] and saved after the tour is created.
class AudienceEditor extends ConsumerStatefulWidget {
  const AudienceEditor({
    super.key,
    this.tripId,
    this.pending = const [],
    this.onPendingChanged,
  });

  final String? tripId;
  final List<String> pending;
  final ValueChanged<List<String>>? onPendingChanged;

  @override
  ConsumerState<AudienceEditor> createState() => _AudienceEditorState();
}

class _AudienceEditorState extends ConsumerState<AudienceEditor> {
  final _email = TextEditingController();
  String? _error;
  bool _busy = false;

  @override
  void dispose() {
    _email.dispose();
    super.dispose();
  }

  Future<void> _add() async {
    final email = _email.text.trim().toLowerCase();
    final problem = BookingRules.email(email);
    if (problem != null) {
      setState(() => _error = problem);
      return;
    }
    final tripId = widget.tripId;
    if (tripId == null) {
      if (widget.pending.contains(email)) {
        setState(() => _error = 'Already added');
        return;
      }
      widget.onPendingChanged?.call([...widget.pending, email]);
      _email.clear();
      setState(() => _error = null);
      return;
    }
    if (_busy) return;
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      await ref.read(backendProvider).addAudience(tripId, email);
      _email.clear();
      if (mounted) showSuccess(context, '$email can now see this tour');
    } on BackendFailure catch (e) {
      if (mounted) setState(() => _error = e.message);
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final tripId = widget.tripId;
    final saved = tripId == null
        ? const []
        : ref.watch(tripAudienceProvider(tripId));
    final entries = <(String email, bool linked, VoidCallback onRemove)>[
      for (final a in saved)
        (
          a.email,
          a.userId != null,
          () async {
            try {
              await ref.read(backendProvider).removeAudience(a);
            } on BackendFailure catch (e) {
              if (context.mounted) showError(context, e.message);
            }
          },
        ),
      for (final e in widget.pending)
        (
          e,
          true,
          () => widget.onPendingChanged?.call(
            widget.pending.where((x) => x != e).toList(),
          ),
        ),
    ];

    return AppCard(
      key: const Key('audience-editor'),
      padding: const EdgeInsets.all(14),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text('People who can see it', style: context.text.titleSmall),
          const SizedBox(height: 2),
          Text(
            'Add people by the email they use for TripMate. Members you '
            'invite can always see the tour.',
            style: context.text.bodySmall?.copyWith(
              color: context.palette.muted,
            ),
          ),
          const SizedBox(height: 12),
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Expanded(
                child: TextField(
                  key: const Key('audience-email'),
                  controller: _email,
                  keyboardType: TextInputType.emailAddress,
                  autocorrect: false,
                  textInputAction: TextInputAction.done,
                  onSubmitted: (_) => _add(),
                  decoration: InputDecoration(
                    hintText: 'name@example.com',
                    errorText: _error,
                    prefixIcon: const Icon(LucideIcons.atSign, size: 18),
                  ),
                ),
              ),
              const SizedBox(width: 8),
              Padding(
                padding: const EdgeInsets.only(top: 4),
                child: FilledButton.tonal(
                  key: const Key('audience-add'),
                  onPressed: _busy ? null : _add,
                  child: _busy
                      ? const SizedBox.square(
                          dimension: 18,
                          child: CircularProgressIndicator(strokeWidth: 2),
                        )
                      : const Text('Add'),
                ),
              ),
            ],
          ),
          const SizedBox(height: 10),
          if (entries.isEmpty)
            Text(
              'No one selected yet. Only you and the members can see it.',
              key: const Key('audience-empty'),
              style: context.text.bodySmall?.copyWith(
                color: context.palette.muted,
              ),
            )
          else
            Wrap(
              spacing: 8,
              runSpacing: 8,
              children: [
                for (final (email, linked, onRemove) in entries)
                  InputChip(
                    key: Key('audience-chip-$email'),
                    avatar: Icon(
                      linked ? LucideIcons.userCheck : LucideIcons.mail,
                      size: 16,
                    ),
                    label: Text(email),
                    tooltip: linked
                        ? null
                        : 'No TripMate account yet; they will see it after '
                              'signing up with this email',
                    onDeleted: onRemove,
                    deleteButtonTooltipMessage: 'Remove $email',
                  ),
              ],
            ),
        ],
      ),
    );
  }
}
