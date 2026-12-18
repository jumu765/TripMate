import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:material_ui/material_ui.dart';

import '../../data/backend/backend_failure.dart';
import '../theme/app_colors.dart';

/// Shows a confirmation dialog. Returns true when the user confirms.
Future<bool> showConfirmDialog(
  BuildContext context, {
  required String title,
  required String message,
  String confirmLabel = 'Confirm',
  String cancelLabel = 'Cancel',
  bool destructive = false,
  IconData? icon,
}) async {
  final result = await showDialog<bool>(
    context: context,
    builder: (context) {
      final color = destructive
          ? context.palette.negative
          : context.colors.primary;
      return AlertDialog(
        icon: Icon(
          icon ?? (destructive ? LucideIcons.triangleAlert : LucideIcons.info),
          color: color,
        ),
        title: Text(title, textAlign: TextAlign.center),
        content: Text(message, textAlign: TextAlign.center),
        actionsAlignment: MainAxisAlignment.center,
        actions: [
          TextButton(
            onPressed: () => Navigator.of(context).pop(false),
            child: Text(cancelLabel),
          ),
          FilledButton(
            style: destructive
                ? FilledButton.styleFrom(
                    backgroundColor: context.palette.negative,
                    foregroundColor: Colors.white,
                    minimumSize: const Size(64, 44),
                  )
                : FilledButton.styleFrom(minimumSize: const Size(64, 44)),
            onPressed: () => Navigator.of(context).pop(true),
            child: Text(confirmLabel),
          ),
        ],
      );
    },
  );
  return result ?? false;
}

/// Runs [action] behind a progress dialog that cannot be dismissed, so the
/// user cannot trigger it twice. Afterwards shows [success], or the error
/// message if it failed. Returns true when the action succeeded.
///
/// Safe to use when [action] closes the screen: messages go to the app's
/// [ScaffoldMessenger], captured before the action starts.
Future<bool> runWithProgress(
  BuildContext context,
  Future<void> Function() action, {
  String? success,
  String label = 'Saving…',
}) async {
  final messenger = ScaffoldMessenger.of(context);
  final navigator = Navigator.of(context, rootNavigator: true);
  final positive = context.palette.positive;
  final negative = context.palette.negative;
  showDialog<void>(
    context: context,
    barrierDismissible: false,
    useRootNavigator: true,
    builder: (context) => PopScope(
      canPop: false,
      child: AlertDialog(
        content: Row(
          children: [
            const SizedBox(
              width: 22,
              height: 22,
              child: CircularProgressIndicator(strokeWidth: 2.5),
            ),
            const SizedBox(width: 16),
            Expanded(child: Text(label)),
          ],
        ),
      ),
    ),
  );
  try {
    await action();
    navigator.pop();
    if (success != null) {
      _show(messenger, success, LucideIcons.circleCheck, positive);
    }
    return true;
  } catch (e) {
    navigator.pop();
    final message = e is BackendFailure
        ? e.message
        : 'Something went wrong. Please try again.';
    _show(messenger, message, LucideIcons.circleAlert, negative);
    return false;
  }
}

/// For quick actions that update the screen at once (such as marking a
/// notification read): shows an error snackbar if [future] fails later.
void reportFailure(BuildContext context, Future<void> future) {
  final messenger = ScaffoldMessenger.of(context);
  final negative = context.palette.negative;
  future.catchError((Object e) {
    final message = e is BackendFailure
        ? e.message
        : 'Something went wrong. Please try again.';
    _show(messenger, message, LucideIcons.circleAlert, negative);
  });
}

/// Green success snackbar.
void showSuccess(BuildContext context, String message) {
  _snack(context, message, LucideIcons.circleCheck, context.palette.positive);
}

void showError(BuildContext context, String message) {
  _snack(context, message, LucideIcons.circleAlert, context.palette.negative);
}

void showInfo(BuildContext context, String message) {
  _snack(context, message, LucideIcons.info, context.palette.info);
}

/// For actions that need the backend or are planned for a later phase.
void showComingSoon(BuildContext context, String feature) {
  showDialog<void>(
    context: context,
    builder: (context) => AlertDialog(
      icon: Icon(LucideIcons.sparkles, color: context.colors.secondary),
      title: const Text('Coming in a later phase', textAlign: TextAlign.center),
      content: Text(
        '$feature needs backend integration, which is planned for a '
        'later development phase. Nothing was sent or changed.',
        textAlign: TextAlign.center,
      ),
      actionsAlignment: MainAxisAlignment.center,
      actions: [
        FilledButton(
          onPressed: () => Navigator.of(context).pop(),
          child: const Text('Got it'),
        ),
      ],
    ),
  );
}

void _snack(BuildContext context, String message, IconData icon, Color color) {
  _show(ScaffoldMessenger.of(context), message, icon, color);
}

void _show(
  ScaffoldMessengerState messenger,
  String message,
  IconData icon,
  Color color,
) {
  messenger
    ..hideCurrentSnackBar()
    ..showSnackBar(
      SnackBar(
        content: Row(
          children: [
            Icon(icon, color: color, size: 20),
            const SizedBox(width: 10),
            Expanded(child: Text(message)),
          ],
        ),
        duration: const Duration(seconds: 3),
      ),
    );
}
