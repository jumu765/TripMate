import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:material_ui/material_ui.dart';

import '../config/app_config.dart';
import '../theme/app_colors.dart';
import '../theme/app_theme.dart';

/// Friendly empty state with an illustration-style icon and optional action.
class EmptyState extends StatelessWidget {
  const EmptyState({
    super.key,
    required this.icon,
    required this.title,
    required this.message,
    this.actionLabel,
    this.onAction,
    this.compact = false,
  });

  final IconData icon;
  final String title;
  final String message;
  final String? actionLabel;
  final VoidCallback? onAction;
  final bool compact;

  @override
  Widget build(BuildContext context) {
    final c = context.colors.primary;
    return Center(
      child: Padding(
        padding: EdgeInsets.symmetric(
          horizontal: 32,
          vertical: compact ? 24 : 48,
        ),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Stack(
              alignment: Alignment.center,
              children: [
                Container(
                  width: compact ? 84 : 112,
                  height: compact ? 84 : 112,
                  decoration: BoxDecoration(
                    shape: BoxShape.circle,
                    color: c.withValues(alpha: 0.06),
                  ),
                ),
                Container(
                  width: compact ? 60 : 78,
                  height: compact ? 60 : 78,
                  decoration: BoxDecoration(
                    shape: BoxShape.circle,
                    color: c.withValues(alpha: 0.12),
                  ),
                  child: Icon(icon, size: compact ? 26 : 34, color: c),
                ),
              ],
            ),
            const SizedBox(height: 18),
            Text(
              title,
              textAlign: TextAlign.center,
              style: context.text.titleMedium,
            ),
            const SizedBox(height: 6),
            Text(
              message,
              textAlign: TextAlign.center,
              style: context.text.bodyMedium?.copyWith(
                color: context.palette.muted,
              ),
            ),
            if (actionLabel != null) ...[
              const SizedBox(height: 18),
              FilledButton.tonal(
                onPressed: onAction,
                child: Text(actionLabel!),
              ),
            ],
          ],
        ),
      ),
    );
  }
}

/// Error state with a retry button.
class ErrorState extends StatelessWidget {
  const ErrorState({
    super.key,
    this.title = 'Something went wrong',
    required this.message,
    this.onRetry,
  });

  final String title;
  final String message;
  final VoidCallback? onRetry;

  @override
  Widget build(BuildContext context) {
    return EmptyState(
      icon: LucideIcons.triangleAlert,
      title: title,
      message: message,
      actionLabel: onRetry == null ? null : 'Try again',
      onAction: onRetry,
    );
  }
}

/// Inline error message block for forms.
class InlineError extends StatelessWidget {
  const InlineError(this.message, {super.key});
  final String message;

  @override
  Widget build(BuildContext context) {
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: context.palette.negativeContainer,
        borderRadius: BorderRadius.circular(AppRadius.md),
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Icon(
            LucideIcons.circleAlert,
            size: 18,
            color: context.palette.negative,
          ),
          const SizedBox(width: 10),
          Expanded(
            child: Text(
              message,
              style: context.text.bodyMedium?.copyWith(
                color: context.palette.negative,
              ),
            ),
          ),
        ],
      ),
    );
  }
}

/// Banner reminding the user that this build uses demonstration data.
/// Explains demo-mode behaviour. Renders nothing when the app is connected
/// to the real backend, so demo notes never sit next to real data.
class MockDataBanner extends ConsumerWidget {
  const MockDataBanner({
    super.key,
    this.message =
        'Demo mode: sample data stored only on this device. '
        'Nothing is sent to a server yet.',
    this.margin = const EdgeInsets.fromLTRB(20, 8, 20, 0),
  });

  final String message;
  final EdgeInsets margin;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    if (ref.watch(dataModeProvider) != DataMode.mock) {
      return const SizedBox.shrink();
    }
    return Container(
      margin: margin,
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
      decoration: BoxDecoration(
        color: context.palette.infoContainer,
        borderRadius: BorderRadius.circular(AppRadius.md),
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Icon(LucideIcons.info, size: 16, color: context.palette.info),
          const SizedBox(width: 8),
          Expanded(
            child: Text(
              message,
              style: context.text.bodySmall?.copyWith(
                color: context.palette.info,
                fontWeight: FontWeight.w500,
              ),
            ),
          ),
        ],
      ),
    );
  }
}

/// Simulated loading wrapper: shows a spinner briefly, then [child].
///
/// Used so loading states are visible in the demo. Replace with real
/// async loading (FutureProvider / AsyncValue) when data comes from Supabase.
/// Demo mode only: a short fake load so skeleton states can be previewed.
/// With the real backend the child shows at once (real loading is handled
/// by the sync gate and pull-to-refresh).
class SimulatedLoad extends ConsumerStatefulWidget {
  const SimulatedLoad({
    super.key,
    required this.child,
    this.duration = const Duration(milliseconds: 450),
    this.skeleton,
  });

  final Widget child;
  final Duration duration;
  final Widget? skeleton;

  @override
  ConsumerState<SimulatedLoad> createState() => _SimulatedLoadState();
}

class _SimulatedLoadState extends ConsumerState<SimulatedLoad> {
  late bool _loading = ref.read(dataModeProvider) == DataMode.mock;

  @override
  void initState() {
    super.initState();
    if (!_loading) return;
    Future<void>.delayed(widget.duration, () {
      if (mounted) setState(() => _loading = false);
    });
  }

  @override
  Widget build(BuildContext context) {
    return AnimatedSwitcher(
      duration: const Duration(milliseconds: 250),
      child: _loading
          ? (widget.skeleton ?? const SkeletonList())
          : widget.child,
    );
  }
}

/// Placeholder rows that pulse while content loads.
class SkeletonList extends StatefulWidget {
  const SkeletonList({super.key, this.count = 5});
  final int count;

  @override
  State<SkeletonList> createState() => _SkeletonListState();
}

class _SkeletonListState extends State<SkeletonList>
    with SingleTickerProviderStateMixin {
  late final AnimationController _c = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 900),
  )..repeat(reverse: true);

  @override
  void dispose() {
    _c.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final base = context.palette.surfaceAlt;
    return FadeTransition(
      opacity: Tween<double>(begin: 0.45, end: 1).animate(_c),
      child: ListView.separated(
        physics: const NeverScrollableScrollPhysics(),
        padding: const EdgeInsets.all(20),
        itemCount: widget.count,
        separatorBuilder: (_, _) => const SizedBox(height: 12),
        itemBuilder: (_, _) => Row(
          children: [
            Container(
              width: 48,
              height: 48,
              decoration: BoxDecoration(
                color: base,
                borderRadius: BorderRadius.circular(14),
              ),
            ),
            const SizedBox(width: 12),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Container(height: 14, width: 180, color: base),
                  const SizedBox(height: 8),
                  Container(height: 12, width: 110, color: base),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}
