import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:material_ui/material_ui.dart';

import '../../../app/routes.dart';
import '../../../core/config/app_config.dart';
import '../../../core/theme/app_colors.dart';
import '../../../core/widgets/common.dart';
import '../../../core/widgets/feedback.dart';
import '../../../data/models/trip.dart';
import '../../../data/models/trip_member.dart';
import '../../../data/backend/backend.dart';
import '../../../data/repositories/selectors.dart';
import '../trip_workspace_screen.dart';
import '../widgets/workspace_tab.dart';

/// Muted-trip state is UI-only for now (per trip, in memory).
final mutedTripsProvider = NotifierProvider<MutedTripsNotifier, Set<String>>(
  MutedTripsNotifier.new,
);

class MutedTripsNotifier extends Notifier<Set<String>> {
  @override
  Set<String> build() => {};

  void toggle(String tripId) => state = state.contains(tripId)
      ? ({...state}..remove(tripId))
      : {...state, tripId};
}

class TripSettingsTab extends ConsumerWidget {
  const TripSettingsTab({super.key, required this.trip, required this.role});

  final Trip trip;
  final TripRole role;

  Future<void> _archive(BuildContext context, WidgetRef ref) async {
    final archiving = !trip.isArchived;
    final ok = await showConfirmDialog(
      context,
      title: archiving ? 'Archive this trip?' : 'Restore this trip?',
      message: archiving
          ? 'Archived trips are hidden from your active lists but keep their '
                'full expense history. You can restore it at any time.'
          : 'The trip will appear in your active trip lists again.',
      confirmLabel: archiving ? 'Archive' : 'Restore',
      icon: LucideIcons.archive,
    );
    if (!ok || !context.mounted) return;
    await runWithProgress(
      context,
      () => ref.read(backendProvider).setTripArchived(trip.id, archiving),
      success: archiving ? 'Trip archived' : 'Trip restored',
    );
  }

  Future<void> _cancel(BuildContext context, WidgetRef ref) async {
    final cancelling = !trip.isCancelled;
    final ok = await showConfirmDialog(
      context,
      title: cancelling ? 'Cancel this trip?' : 'Reactivate this trip?',
      message: cancelling
          ? 'Members will see the trip as cancelled. Expenses and '
                'settlements are kept so everyone can still settle up.'
          : 'The trip status will follow its dates again.',
      confirmLabel: cancelling ? 'Cancel trip' : 'Reactivate',
      cancelLabel: 'Back',
      destructive: cancelling,
    );
    if (!ok || !context.mounted) return;
    await runWithProgress(
      context,
      () => ref.read(backendProvider).setTripCancelled(trip.id, cancelling),
      success: cancelling ? 'Trip cancelled' : 'Trip reactivated',
    );
  }

  Future<void> _leave(BuildContext context, WidgetRef ref) async {
    final balance = ref.read(myTripBalanceProvider(trip.id));
    if (balance != null && balance.netCents != 0) {
      await showConfirmDialog(
        context,
        title: 'Settle up first',
        message:
            'You still have an open balance in this trip. Record your '
            'settlements before leaving so the group totals stay correct.',
        confirmLabel: 'OK',
        cancelLabel: 'Close',
      );
      return;
    }
    if (!context.mounted) return;
    final ok = await showConfirmDialog(
      context,
      title: 'Leave this trip?',
      message: 'You will lose access to its itinerary and expenses.',
      confirmLabel: 'Leave trip',
      destructive: true,
    );
    if (!ok || !context.mounted) return;
    final router = GoRouter.of(context);
    final left = await runWithProgress(
      context,
      () => ref.read(backendProvider).leaveTrip(trip.id),
      label: 'Leaving…',
      success: 'You left ${trip.title}',
    );
    if (left) router.go(AppRoutes.trips);
  }

  Future<void> _delete(BuildContext context, WidgetRef ref) async {
    final ok = await showConfirmDialog(
      context,
      title: 'Delete "${trip.title}"?',
      message:
          'This permanently deletes the trip, its itinerary, members, '
          'expenses and settlements. This cannot be undone.',
      confirmLabel: 'Delete forever',
      destructive: true,
      icon: LucideIcons.trash2,
    );
    if (!ok || !context.mounted) return;
    final router = GoRouter.of(context);
    final backend = ref.read(backendProvider);
    final deleted = await runWithProgress(
      context,
      () => backend.deleteTrip(trip.id),
      label: 'Deleting…',
      success: backend.mode == DataMode.mock
          ? 'Trip deleted from this device'
          : 'Trip deleted',
    );
    if (deleted) router.go(AppRoutes.trips);
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final muted = ref.watch(mutedTripsProvider).contains(trip.id);

    return WorkspaceTab(
      storageKey: 'settings',
      slivers: [
        if (!role.canEditTrip)
          const SliverToBoxAdapter(
            child: ReadOnlyHint(
              'Only the owner and admins can change trip settings.',
            ),
          ),
        SliverPadding(
          padding: const EdgeInsets.fromLTRB(20, 16, 20, 0),
          sliver: SliverList.list(
            children: [
              _Group(
                title: 'Trip',
                children: [
                  _Tile(
                    icon: LucideIcons.pencil,
                    title: 'Edit trip details',
                    subtitle: 'Title, dates, budget, cover and visibility',
                    enabled: role.canEditTrip,
                    onTap: () => context.push(AppRoutes.editTrip(trip.id)),
                  ),
                  _Tile(
                    icon: LucideIcons.shieldCheck,
                    title: 'Roles & permissions',
                    subtitle: 'What owners, admins and members can do',
                    onTap: () =>
                        context.push(AppRoutes.tripPermissions(trip.id)),
                  ),
                  _Tile(
                    icon: LucideIcons.chartPie,
                    title: 'Trip report',
                    subtitle: 'Budget vs actual, categories, contributions',
                    onTap: () => context.push(AppRoutes.tripReport(trip.id)),
                  ),
                  _Tile(
                    icon: LucideIcons.share2,
                    title: 'Share invite link',
                    subtitle: 'Needs backend — coming later',
                    enabled: role.canManageMembers,
                    onTap: () => showComingSoon(context, 'Invite links'),
                  ),
                ],
              ),
              const SizedBox(height: 16),
              _Group(
                title: 'Notifications',
                children: [
                  SwitchListTile(
                    secondary: const Icon(LucideIcons.bellOff),
                    title: const Text('Mute this trip'),
                    subtitle: const Text('Stop updates from this trip only'),
                    value: muted,
                    onChanged: (_) {
                      ref.read(mutedTripsProvider.notifier).toggle(trip.id);
                      showInfo(
                        context,
                        muted ? 'Trip unmuted' : 'Trip muted on this device',
                      );
                    },
                  ),
                ],
              ),
              const SizedBox(height: 16),
              _Group(
                title: 'Danger zone',
                danger: true,
                children: [
                  if (role.canEditTrip) ...[
                    _Tile(
                      icon: LucideIcons.archive,
                      title: trip.isArchived ? 'Restore trip' : 'Archive trip',
                      subtitle: trip.isArchived
                          ? 'Move back to your active trips'
                          : 'Hide from lists, keep history',
                      onTap: () => _archive(context, ref),
                    ),
                    _Tile(
                      icon: LucideIcons.circleX,
                      title: trip.isCancelled
                          ? 'Reactivate trip'
                          : 'Cancel trip',
                      subtitle: trip.isCancelled
                          ? 'Status follows the dates again'
                          : 'Mark the trip as called off',
                      danger: !trip.isCancelled,
                      onTap: () => _cancel(context, ref),
                    ),
                  ],
                  if (role != TripRole.owner)
                    _Tile(
                      icon: LucideIcons.logOut,
                      title: 'Leave trip',
                      subtitle: 'Settle your balance first',
                      danger: true,
                      onTap: () => _leave(context, ref),
                    ),
                  if (role.canDeleteTrip)
                    _Tile(
                      icon: LucideIcons.trash2,
                      title: 'Delete trip',
                      subtitle: 'Permanently remove everything',
                      danger: true,
                      onTap: () => _delete(context, ref),
                    ),
                ],
              ),
            ],
          ),
        ),
      ],
    );
  }
}

class _Group extends StatelessWidget {
  const _Group({
    required this.title,
    required this.children,
    this.danger = false,
  });

  final String title;
  final List<Widget> children;
  final bool danger;

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Padding(
          padding: const EdgeInsets.only(left: 4, bottom: 8),
          child: Text(
            title.toUpperCase(),
            style: context.text.labelSmall?.copyWith(
              color: danger ? context.palette.negative : context.palette.muted,
              letterSpacing: 1.1,
              fontWeight: FontWeight.w700,
            ),
          ),
        ),
        AppCard(
          padding: const EdgeInsets.symmetric(vertical: 4),
          child: Column(children: children),
        ),
      ],
    );
  }
}

class _Tile extends StatelessWidget {
  const _Tile({
    required this.icon,
    required this.title,
    required this.subtitle,
    required this.onTap,
    this.enabled = true,
    this.danger = false,
  });

  final IconData icon;
  final String title;
  final String subtitle;
  final VoidCallback onTap;
  final bool enabled;
  final bool danger;

  @override
  Widget build(BuildContext context) {
    final color = danger ? context.palette.negative : null;
    return ListTile(
      enabled: enabled,
      leading: Icon(icon, color: color),
      title: Text(title, style: TextStyle(color: color)),
      subtitle: Text(subtitle),
      trailing: Icon(
        enabled ? LucideIcons.chevronRight : LucideIcons.lock,
        size: 18,
      ),
      onTap: onTap,
    );
  }
}
