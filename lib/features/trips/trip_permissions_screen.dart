import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:material_ui/material_ui.dart';

import '../../app/not_found_screen.dart';
import '../../core/theme/app_colors.dart';
import '../../core/theme/app_theme.dart';
import '../../core/widgets/badges.dart';
import '../../core/widgets/common.dart';
import '../../core/widgets/feedback.dart';
import '../../core/widgets/states.dart';
import '../../data/backend/backend.dart';
import '../../data/models/trip.dart';
import '../../data/models/trip_member.dart';
import '../../data/repositories/selectors.dart';

/// The owner-editable member permissions stored on the trip. The database
/// enforces them; the switches only change the stored setting.
Map<String, bool> _permissionsOf(Trip trip) => {
  'add_expenses': trip.memberCanAddExpenses,
  'edit_own_expenses': trip.memberCanEditOwnExpenses,
  'add_itinerary': trip.memberCanAddItinerary,
  'invite_members': trip.memberCanInvite,
  // Not configurable: every member can always see the trip's balances.
  'see_all_balances': true,
};

Trip _withPermission(Trip trip, String key, bool value) => switch (key) {
  'add_expenses' => trip.copyWith(memberCanAddExpenses: value),
  'edit_own_expenses' => trip.copyWith(memberCanEditOwnExpenses: value),
  'add_itinerary' => trip.copyWith(memberCanAddItinerary: value),
  'invite_members' => trip.copyWith(memberCanInvite: value),
  _ => trip,
};

const _permissionLabels = {
  'add_expenses': ('Add expenses', LucideIcons.receipt),
  'edit_own_expenses': ('Edit their own expenses', LucideIcons.pencil),
  'add_itinerary': ('Add itinerary activities', LucideIcons.calendarPlus),
  'invite_members': ('Invite new members', LucideIcons.userPlus),
  'see_all_balances': ("See everyone's balances", LucideIcons.eye),
};

/// What each role can do, plus owner-editable member permissions.
class TripPermissionsScreen extends ConsumerWidget {
  const TripPermissionsScreen({super.key, required this.tripId});
  final String tripId;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final role = ref.watch(myRoleProvider(tripId));
    final trip = ref.watch(tripByIdProvider(tripId));
    if (trip == null) return const NotFoundScreen(title: 'Trip not found');
    final perms = _permissionsOf(trip);
    final isOwner = role == TripRole.owner;

    const matrix = [
      ('View trip, itinerary & expenses', true, true, true),
      ('Add expenses & activities', true, true, true),
      ('Edit trip details', true, true, false),
      ('Approve join requests & invite', true, true, false),
      ('Change member roles', true, false, false),
      ('Archive or cancel trip', true, true, false),
      ('Delete trip', true, false, false),
    ];

    return Scaffold(
      appBar: AppBar(title: const Text('Roles & permissions')),
      body: ListView(
        padding: const EdgeInsets.fromLTRB(20, 8, 20, 32),
        children: [
          const MockDataBanner(
            margin: EdgeInsets.only(bottom: 16),
            message:
                'Demo mode: these settings change sample data only. With '
                'Supabase they are enforced by the database, not just by '
                'hiding buttons.',
          ),
          Text('Role overview', style: context.text.titleMedium),
          const SizedBox(height: 10),
          AppCard(
            padding: EdgeInsets.zero,
            child: Column(
              children: [
                Padding(
                  padding: const EdgeInsets.fromLTRB(14, 12, 14, 8),
                  child: Row(
                    children: const [
                      Expanded(child: SizedBox()),
                      SizedBox(
                        width: 62,
                        child: Center(child: RoleBadge(TripRole.owner)),
                      ),
                      SizedBox(
                        width: 62,
                        child: Center(child: RoleBadge(TripRole.admin)),
                      ),
                      SizedBox(
                        width: 62,
                        child: Center(child: RoleBadge(TripRole.member)),
                      ),
                    ],
                  ),
                ),
                const Divider(),
                for (final (label, owner, admin, member) in matrix)
                  Padding(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 14,
                      vertical: 10,
                    ),
                    child: Row(
                      children: [
                        Expanded(
                          child: Text(label, style: context.text.bodyMedium),
                        ),
                        for (final allowed in [owner, admin, member])
                          SizedBox(
                            width: 62,
                            child: Icon(
                              allowed ? LucideIcons.check : LucideIcons.minus,
                              size: 18,
                              color: allowed
                                  ? context.palette.positive
                                  : context.palette.muted,
                            ),
                          ),
                      ],
                    ),
                  ),
              ],
            ),
          ),
          const SizedBox(height: 24),
          Text('Member permissions', style: context.text.titleMedium),
          const SizedBox(height: 4),
          Text(
            isOwner
                ? 'Choose what regular members are allowed to do.'
                : 'Only the trip owner can change these.',
            style: context.text.bodySmall?.copyWith(
              color: context.palette.muted,
            ),
          ),
          const SizedBox(height: 10),
          AppCard(
            padding: const EdgeInsets.symmetric(vertical: 4),
            child: Column(
              children: [
                for (final entry in _permissionLabels.entries)
                  SwitchListTile(
                    secondary: Icon(entry.value.$2),
                    title: Text(entry.value.$1),
                    subtitle: entry.key == 'see_all_balances'
                        ? const Text('Always on: balances are shared')
                        : null,
                    value: perms[entry.key] ?? false,
                    onChanged: isOwner && entry.key != 'see_all_balances'
                        ? (v) => runWithProgress(
                            context,
                            () => ref
                                .read(backendProvider)
                                .updateTrip(
                                  _withPermission(trip, entry.key, v),
                                ),
                            success: 'Permission updated',
                          )
                        : null,
                  ),
              ],
            ),
          ),
          const SizedBox(height: 16),
          Container(
            padding: const EdgeInsets.all(14),
            decoration: BoxDecoration(
              color: context.palette.surfaceAlt,
              borderRadius: BorderRadius.circular(AppRadius.md),
            ),
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Icon(LucideIcons.info, size: 18, color: context.palette.muted),
                const SizedBox(width: 10),
                Expanded(
                  child: Text(
                    'Change an individual member\'s role from the Members tab '
                    'by tapping their name.',
                    style: context.text.bodySmall,
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}
