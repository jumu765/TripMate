import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:material_ui/material_ui.dart';

import '../core/config/app_config.dart';
import '../core/theme/app_colors.dart';
import '../core/widgets/states.dart';
import '../data/backend/backend.dart';
import '../features/auth/auth_controller.dart';

/// Sits above every route.
///
/// Backend mode: while a signed-in user's data loads for the first time it
/// shows a loading screen, and if that load fails, an error with Retry.
/// When a later reload fails (for example offline) the last loaded data
/// stays on screen with a strip saying so.
///
/// Demo mode: passes the screen through unchanged.
class SyncGate extends ConsumerWidget {
  const SyncGate({super.key, required this.child});

  final Widget child;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    // Demo mode has no corner ribbon (removed at the owner's request);
    // screens that would act on real data still show a MockDataBanner.
    if (ref.watch(dataModeProvider) == DataMode.mock) return child;

    final signedIn = ref.watch(authProvider.select((a) => a.isSignedIn));
    if (!signedIn) return child;

    final sync = ref.watch(syncStatusProvider);
    void retry() => ref.read(backendProvider).refresh();

    if (!sync.loadedOnce) {
      final error = sync.error;
      return Scaffold(
        body: SafeArea(
          child: error != null && !sync.loading
              ? ErrorState(
                  title: error.isNetwork ? "You're offline" : "Couldn't load",
                  message: error.message,
                  onRetry: retry,
                )
              : const Center(
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      CircularProgressIndicator(),
                      SizedBox(height: 16),
                      Text('Loading your trips…'),
                    ],
                  ),
                ),
        ),
      );
    }

    final error = sync.error;
    if (error == null) return child;
    return Column(
      children: [
        Material(
          color: context.palette.warning.withValues(alpha: 0.18),
          child: SafeArea(
            bottom: false,
            child: Padding(
              padding: const EdgeInsets.fromLTRB(16, 6, 4, 6),
              child: Row(
                children: [
                  Icon(
                    error.isNetwork
                        ? LucideIcons.wifiOff
                        : LucideIcons.cloudOff,
                    size: 16,
                  ),
                  const SizedBox(width: 8),
                  Expanded(
                    child: Text(
                      error.isNetwork
                          ? 'Offline. Showing the data loaded last.'
                          : "Couldn't refresh. Showing the data loaded last.",
                      style: Theme.of(context).textTheme.labelMedium,
                    ),
                  ),
                  TextButton(
                    onPressed: sync.loading ? null : retry,
                    child: Text(sync.loading ? 'Retrying…' : 'Retry'),
                  ),
                ],
              ),
            ),
          ),
        ),
        Expanded(
          child: MediaQuery.removePadding(
            context: context,
            removeTop: true,
            child: child,
          ),
        ),
      ],
    );
  }
}
