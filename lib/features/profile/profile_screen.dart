import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:material_ui/material_ui.dart';

import '../../app/routes.dart';
import '../../core/theme/app_colors.dart';
import '../../core/utils/formatters.dart';
import '../../core/widgets/common.dart';
import '../../core/widgets/feedback.dart';
import '../../core/widgets/user_avatar.dart';
import '../../data/models/trip.dart';
import '../../data/repositories/selectors.dart';
import '../auth/auth_controller.dart';

class ProfileScreen extends ConsumerWidget {
  const ProfileScreen({super.key});

  Future<void> _signOut(BuildContext context, WidgetRef ref) async {
    final ok = await showConfirmDialog(
      context,
      title: 'Sign out?',
      message: 'You will need to sign in again to see your trips.',
      confirmLabel: 'Sign out',
      icon: LucideIcons.logOut,
    );
    if (!ok || !context.mounted) return;
    await ref.read(authProvider.notifier).signOut();
    if (context.mounted) context.go(AppRoutes.signIn);
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final user = ref.watch(currentUserProvider);
    final trips = ref.watch(myTripsProvider);
    final summary = ref.watch(myMoneySummaryProvider);
    final invites = ref.watch(myInvitationsProvider).length;
    final completed = trips
        .where((t) => t.status == TripStatus.completed)
        .length;

    return Scaffold(
      appBar: AppBar(
        title: const Text('Profile'),
        actions: [
          IconButton(
            tooltip: 'Settings',
            icon: const Icon(LucideIcons.settings),
            onPressed: () => context.push(AppRoutes.settings),
          ),
        ],
      ),
      body: ListView(
        padding: const EdgeInsets.fromLTRB(20, 8, 20, 32),
        children: [
          Column(
            children: [
              UserAvatar(user: user, size: 96),
              const SizedBox(height: 12),
              Text(user.name, style: context.text.headlineSmall),
              const SizedBox(height: 2),
              Text(
                user.email,
                style: context.text.bodyMedium?.copyWith(
                  color: context.palette.muted,
                ),
              ),
              if (user.bio.isNotEmpty) ...[
                const SizedBox(height: 8),
                Text(
                  user.bio,
                  textAlign: TextAlign.center,
                  style: context.text.bodyMedium,
                ),
              ],
              const SizedBox(height: 12),
              OutlinedButton.icon(
                onPressed: () => context.push(AppRoutes.editProfile),
                icon: const Icon(LucideIcons.pencil, size: 16),
                label: const Text('Edit profile'),
              ),
            ],
          ),
          const SizedBox(height: 20),
          Row(
            children: [
              Expanded(
                child: StatTile(
                  label: 'Trips',
                  value: '${trips.length}',
                  icon: LucideIcons.map,
                ),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: StatTile(
                  label: 'Completed',
                  value: '$completed',
                  icon: LucideIcons.flag,
                  color: context.palette.positive,
                ),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: StatTile(
                  label: 'Balance',
                  value: Money.compact(summary.netCents),
                  icon: LucideIcons.wallet,
                  color: summary.netCents < 0
                      ? context.palette.negative
                      : context.palette.positive,
                ),
              ),
            ],
          ),
          const SizedBox(height: 20),
          AppCard(
            padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
            child: Column(
              children: [
                InfoRow(
                  icon: LucideIcons.phone,
                  label: 'Phone',
                  value: user.phone.isEmpty ? 'Not added' : user.phone,
                ),
                InfoRow(
                  icon: LucideIcons.globe,
                  label: 'Country',
                  value: user.country.isEmpty ? 'Not set' : user.country,
                ),
                InfoRow(
                  icon: LucideIcons.calendarDays,
                  label: 'Member since',
                  value: Dates.month(user.joinedAt),
                ),
              ],
            ),
          ),
          const SizedBox(height: 16),
          _MenuGroup(
            items: [
              _MenuItem(
                LucideIcons.mail,
                'Trip invitations',
                badge: invites,
                onTap: () => context.push(AppRoutes.invitations),
              ),
              _MenuItem(
                LucideIcons.ticket,
                'My bookings',
                badge: ref
                    .watch(myBookingsProvider)
                    .where((b) => b.isOpen)
                    .length,
                onTap: () => context.push(AppRoutes.myBookings),
              ),
              _MenuItem(
                LucideIcons.bell,
                'Notifications',
                onTap: () => context.push(AppRoutes.notifications),
              ),
              _MenuItem(
                LucideIcons.scale,
                'Balances & settlements',
                onTap: () => context.push(AppRoutes.balances),
              ),
              _MenuItem(
                LucideIcons.chartPie,
                'Spending analytics',
                onTap: () => context.push(AppRoutes.analytics),
              ),
            ],
          ),
          const SizedBox(height: 12),
          _MenuGroup(
            items: [
              _MenuItem(
                LucideIcons.settings,
                'Settings',
                onTap: () => context.push(AppRoutes.settings),
              ),
              _MenuItem(
                LucideIcons.lifeBuoy,
                'Help & support',
                onTap: () => context.push(AppRoutes.help),
              ),
              _MenuItem(
                LucideIcons.info,
                'About TripMate',
                onTap: () => context.push(AppRoutes.about),
              ),
              if (user.isSystemAdmin)
                _MenuItem(
                  LucideIcons.shieldCheck,
                  'Admin console',
                  onTap: () => context.push(AppRoutes.admin),
                ),
            ],
          ),
          const SizedBox(height: 12),
          _MenuGroup(
            items: [
              _MenuItem(
                LucideIcons.logOut,
                'Sign out',
                destructive: true,
                onTap: () => _signOut(context, ref),
              ),
            ],
          ),
        ],
      ),
    );
  }
}

class _MenuItem {
  const _MenuItem(
    this.icon,
    this.label, {
    required this.onTap,
    this.badge = 0,
    this.destructive = false,
  });
  final IconData icon;
  final String label;
  final VoidCallback onTap;
  final int badge;
  final bool destructive;
}

class _MenuGroup extends StatelessWidget {
  const _MenuGroup({required this.items});
  final List<_MenuItem> items;

  @override
  Widget build(BuildContext context) {
    return AppCard(
      padding: EdgeInsets.zero,
      child: Column(
        children: [
          for (final (i, item) in items.indexed) ...[
            if (i > 0) const Divider(height: 1, indent: 56),
            ListTile(
              leading: Icon(
                item.icon,
                size: 20,
                color: item.destructive ? context.colors.error : null,
              ),
              title: Text(
                item.label,
                style: item.destructive
                    ? TextStyle(color: context.colors.error)
                    : null,
              ),
              trailing: item.badge > 0
                  ? Badge(label: Text('${item.badge}'))
                  : item.destructive
                  ? null
                  : const Icon(LucideIcons.chevronRight, size: 18),
              onTap: item.onTap,
            ),
          ],
        ],
      ),
    );
  }
}
