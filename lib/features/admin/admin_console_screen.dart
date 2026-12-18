import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:material_ui/material_ui.dart';

import '../../core/config/app_config.dart';
import '../../data/backend/backend.dart';
import '../../data/backend/mappers.dart';

import '../../app/not_found_screen.dart';
import '../../app/routes.dart';
import '../../core/theme/app_colors.dart';
import '../../core/utils/formatters.dart';
import '../../core/widgets/badges.dart';
import '../../core/widgets/common.dart';
import '../../core/widgets/feedback.dart';
import '../../core/widgets/states.dart';
import '../../core/widgets/user_avatar.dart';
import '../../data/models/trip.dart';
import '../../data/models/trip_member.dart';
import '../../data/repositories/repositories.dart';
import '../../data/repositories/selectors.dart';

/// Read-only system overview for administrators. In the real app this data
/// must come from server-side admin endpoints protected by RLS; nothing here
/// grants privileges by itself.
/// Platform-wide totals from the server (backend mode only).
final adminOverviewProvider = FutureProvider.autoDispose<Map<String, dynamic>>((
  ref,
) async {
  final db = ref.watch(supabaseClientProvider);
  final result = await db.rpc<dynamic>('admin_overview');
  return Map<String, dynamic>.from(result as Map);
});

class AdminConsoleScreen extends ConsumerWidget {
  const AdminConsoleScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final me = ref.watch(currentUserProvider);
    if (!me.isSystemAdmin) {
      return const NotFoundScreen(
        title: 'Not available',
        message: 'This area is only for system administrators.',
      );
    }
    final users = ref.watch(usersProvider);
    final trips = ref.watch(tripsProvider);
    final members = ref.watch(membersProvider);
    final expenses = ref.watch(expensesProvider);
    final settlements = ref.watch(settlementsProvider);
    final requests = members
        .where((m) => m.status == MembershipStatus.requested)
        .toList();
    final invites = members
        .where((m) => m.status == MembershipStatus.invited)
        .toList();
    var totalSpend = expenses.fold(0, (a, e) => a + e.amountCents);
    var userCount = users.length;
    var tripCount = trips.length;
    var ongoing = trips.where((t) => t.status == TripStatus.ongoing).length;
    var expenseCount = expenses.length;
    var settlementCount = settlements.length;
    var requestCount = requests.length;
    var inviteCount = invites.length;

    // Backend mode: platform-wide totals come from the server-side
    // admin_overview() function, which checks the admin flag itself.
    final remote = ref.isDemo ? null : ref.watch(adminOverviewProvider);
    final stats = remote?.value;
    if (stats != null) {
      int n(String key) => (stats[key] as num?)?.toInt() ?? 0;
      userCount = n('users');
      tripCount = n('trips');
      ongoing = n('active_trips');
      expenseCount = n('expenses');
      totalSpend = paisaFrom(stats['expense_total']);
      settlementCount = n('settlements');
      requestCount = n('pending_requests');
      inviteCount = n('pending_invitations');
    }

    return DefaultTabController(
      length: 4,
      child: Scaffold(
        appBar: AppBar(
          title: const Text('Admin console'),
          bottom: const TabBar(
            isScrollable: true,
            tabAlignment: TabAlignment.start,
            tabs: [
              Tab(text: 'Overview'),
              Tab(text: 'Trips'),
              Tab(text: 'Users'),
              Tab(text: 'Requests'),
            ],
          ),
        ),
        body: TabBarView(
          children: [
            ListView(
              padding: const EdgeInsets.fromLTRB(20, 8, 20, 32),
              children: [
                const MockDataBanner(
                  margin: EdgeInsets.only(bottom: 16),
                  message:
                      'Sample data. Real admin data must come from protected '
                      'server endpoints.',
                ),
                if (remote != null && remote.hasError && stats == null)
                  ErrorState(
                    title: "Couldn't load platform totals",
                    message: BackendFailure.from(remote.error!).message,
                    onRetry: () => ref.invalidate(adminOverviewProvider),
                  )
                else if (remote != null && stats == null)
                  const Padding(
                    padding: EdgeInsets.all(32),
                    child: Center(child: CircularProgressIndicator()),
                  )
                else
                  GridView.count(
                    crossAxisCount: 2,
                    shrinkWrap: true,
                    physics: const NeverScrollableScrollPhysics(),
                    mainAxisSpacing: 10,
                    crossAxisSpacing: 10,
                    childAspectRatio: 1.3,
                    children: [
                      StatTile(
                        label: 'Users',
                        value: '$userCount',
                        icon: LucideIcons.users,
                      ),
                      StatTile(
                        label: 'Trips',
                        value: '$tripCount',
                        icon: LucideIcons.map,
                        caption: '$ongoing ongoing',
                      ),
                      StatTile(
                        label: 'Expenses logged',
                        value: Money.compact(totalSpend),
                        icon: LucideIcons.receipt,
                        caption: '$expenseCount entries',
                      ),
                      StatTile(
                        label: 'Settlements',
                        value: '$settlementCount',
                        icon: LucideIcons.arrowRightLeft,
                      ),
                      StatTile(
                        label: 'Join requests',
                        value: '$requestCount',
                        icon: LucideIcons.userPlus,
                        color: context.palette.warning,
                      ),
                      StatTile(
                        label: 'Open invitations',
                        value: '$inviteCount',
                        icon: LucideIcons.mail,
                        color: context.palette.info,
                      ),
                    ],
                  ),
                if (!ref.isDemo)
                  Padding(
                    padding: const EdgeInsets.only(top: 12),
                    child: Text(
                      'Totals above cover the whole platform. The breakdown '
                      'and lists below show only trips and people you share '
                      'a trip with.',
                      style: context.text.bodySmall?.copyWith(
                        color: context.palette.muted,
                      ),
                    ),
                  ),
                const SizedBox(height: 16),
                Text('Trips by status', style: context.text.titleMedium),
                const SizedBox(height: 8),
                AppCard(
                  child: Column(
                    children: [
                      for (final s in TripStatus.values)
                        Padding(
                          padding: const EdgeInsets.symmetric(vertical: 6),
                          child: Row(
                            children: [
                              SizedBox(width: 90, child: Text(s.label)),
                              Expanded(
                                child: ProgressBar(
                                  value: trips.isEmpty
                                      ? 0
                                      : trips
                                                .where((t) => t.status == s)
                                                .length /
                                            trips.length,
                                ),
                              ),
                              const SizedBox(width: 10),
                              Text(
                                '${trips.where((t) => t.status == s).length}',
                              ),
                            ],
                          ),
                        ),
                    ],
                  ),
                ),
              ],
            ),
            ListView.separated(
              padding: const EdgeInsets.symmetric(vertical: 8),
              itemCount: trips.length,
              separatorBuilder: (_, _) => const Divider(height: 1),
              itemBuilder: (_, i) {
                final t = trips[i];
                final count = members
                    .where((m) => m.tripId == t.id && m.isActive)
                    .length;
                return ListTile(
                  title: Text(t.title),
                  subtitle: Text(
                    '${t.destination} · ${t.visibility.label} · $count members',
                  ),
                  trailing: TripStatusBadge(t.status),
                  onTap: () => context.push(AppRoutes.exploreTrip(t.id)),
                );
              },
            ),
            ListView.separated(
              padding: const EdgeInsets.symmetric(vertical: 8),
              itemCount: users.length,
              separatorBuilder: (_, _) => const Divider(height: 1, indent: 72),
              itemBuilder: (_, i) {
                final u = users[i];
                return ListTile(
                  leading: UserAvatar(user: u, size: 40),
                  title: Text(u.name),
                  subtitle: Text(u.email),
                  trailing: u.isSystemAdmin
                      ? const Icon(LucideIcons.shieldCheck, size: 18)
                      : IconButton(
                          tooltip: 'Moderate',
                          icon: const Icon(LucideIcons.ellipsisVertical),
                          onPressed: () =>
                              showComingSoon(context, 'User moderation'),
                        ),
                );
              },
            ),
            requests.isEmpty && invites.isEmpty
                ? const EmptyState(
                    icon: LucideIcons.inbox,
                    title: 'Nothing pending',
                    message: 'There are no open join requests or invitations.',
                  )
                : ListView(
                    padding: const EdgeInsets.symmetric(vertical: 8),
                    children: [
                      for (final m in [...requests, ...invites])
                        _MembershipTile(member: m),
                    ],
                  ),
          ],
        ),
      ),
    );
  }
}

class _MembershipTile extends ConsumerWidget {
  const _MembershipTile({required this.member});
  final TripMember member;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final user = ref.watch(userByIdProvider(member.userId));
    final trip = ref.watch(tripByIdProvider(member.tripId));
    return ListTile(
      leading: UserAvatar(user: user, size: 40),
      title: Text(user?.name ?? 'Unknown'),
      subtitle: Text(
        '${trip?.title ?? 'Unknown trip'} · ${Dates.relative(member.createdAt)}',
      ),
      trailing: MembershipBadge(member.status),
    );
  }
}
