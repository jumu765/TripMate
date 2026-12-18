import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:material_ui/material_ui.dart';

import '../../app/routes.dart';
import '../../core/theme/app_colors.dart';
import '../../core/utils/formatters.dart';
import '../../core/widgets/badges.dart';
import '../../core/widgets/common.dart';
import '../../core/widgets/user_avatar.dart';
import '../../data/models/booking.dart';
import '../../data/models/trip.dart';
import '../../data/models/trip_member.dart';
import '../../data/repositories/selectors.dart';
import '../trips/trip_workspace_screen.dart';
import '../trips/widgets/workspace_tab.dart';

class MembersTab extends ConsumerWidget {
  const MembersTab({super.key, required this.trip, required this.role});

  final Trip trip;
  final TripRole role;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final all = ref.watch(tripMembershipsProvider(trip.id));
    final active = ref.watch(activeMembersProvider(trip.id));
    final invited = all
        .where((m) => m.status == MembershipStatus.invited)
        .toList();
    final requested = all
        .where((m) => m.status == MembershipStatus.requested)
        .toList();
    final declined = all
        .where((m) => m.status == MembershipStatus.declined)
        .toList();
    final pendingBookings = ref
        .watch(tripBookingsProvider(trip.id))
        .where((b) => b.status == BookingStatus.pending)
        .toList();
    final places = ref.watch(tripPlacesProvider(trip.id));

    return WorkspaceTab(
      storageKey: 'members',
      slivers: [
        if (!role.canManageMembers)
          const SliverToBoxAdapter(
            child: ReadOnlyHint(
              'Only the owner and admins can invite or manage members.',
            ),
          ),
        if (role.canManageMembers && requested.isNotEmpty)
          SliverToBoxAdapter(
            child: Padding(
              padding: const EdgeInsets.fromLTRB(20, 16, 20, 0),
              child: AppCard(
                color: context.palette.warningContainer,
                borderColor: Colors.transparent,
                padding: const EdgeInsets.all(12),
                onTap: () => context.push(AppRoutes.joinRequests(trip.id)),
                child: Row(
                  children: [
                    AvatarStack(
                      userIds: requested.map((m) => m.userId).toList(),
                      size: 30,
                    ),
                    const SizedBox(width: 10),
                    Expanded(
                      child: Text(
                        '${requested.length} pending join request${requested.length == 1 ? '' : 's'}',
                        style: context.text.titleSmall?.copyWith(
                          color: context.palette.warning,
                        ),
                      ),
                    ),
                    FilledButton(
                      style: FilledButton.styleFrom(
                        minimumSize: const Size(0, 36),
                        backgroundColor: context.palette.warning,
                      ),
                      onPressed: () =>
                          context.push(AppRoutes.joinRequests(trip.id)),
                      child: const Text('Review'),
                    ),
                  ],
                ),
              ),
            ),
          ),
        if (role.canManageMembers && pendingBookings.isNotEmpty)
          SliverToBoxAdapter(
            child: Padding(
              padding: const EdgeInsets.fromLTRB(20, 12, 20, 0),
              child: AppCard(
                key: const Key('members-pending-bookings'),
                padding: const EdgeInsets.all(12),
                onTap: () => context.push(AppRoutes.tripBookings(trip.id)),
                child: Row(
                  children: [
                    Icon(LucideIcons.ticket, color: context.colors.primary),
                    const SizedBox(width: 10),
                    Expanded(
                      child: Text(
                        '${pendingBookings.length} booking request'
                        '${pendingBookings.length == 1 ? '' : 's'} waiting '
                        'for approval',
                        style: context.text.titleSmall,
                      ),
                    ),
                    const Icon(LucideIcons.chevronRight, size: 18),
                  ],
                ),
              ),
            ),
          ),
        SliverToBoxAdapter(
          child: SectionHeader(
            title:
                'Members (${active.length}) · '
                '${places.left} of ${trip.maxMembers} places left',
            actionLabel: role.canManageMembers ? 'Invite' : null,
            onAction: () => context.push(AppRoutes.inviteMember(trip.id)),
          ),
        ),
        SliverList.builder(
          itemCount: active.length,
          itemBuilder: (context, i) =>
              _MemberRow(trip: trip, member: active[i]),
        ),
        if (invited.isNotEmpty) ...[
          SliverToBoxAdapter(
            child: SectionHeader(title: 'Invited (${invited.length})'),
          ),
          SliverList.builder(
            itemCount: invited.length,
            itemBuilder: (context, i) =>
                _MemberRow(trip: trip, member: invited[i]),
          ),
        ],
        if (role.canManageMembers && requested.isNotEmpty) ...[
          SliverToBoxAdapter(
            child: SectionHeader(
              title: 'Requested to join (${requested.length})',
              actionLabel: 'Review all',
              onAction: () => context.push(AppRoutes.joinRequests(trip.id)),
            ),
          ),
          SliverList.builder(
            itemCount: requested.length,
            itemBuilder: (context, i) =>
                _MemberRow(trip: trip, member: requested[i]),
          ),
        ],
        if (role.canManageMembers && declined.isNotEmpty) ...[
          SliverToBoxAdapter(
            child: SectionHeader(title: 'Declined (${declined.length})'),
          ),
          SliverList.builder(
            itemCount: declined.length,
            itemBuilder: (context, i) =>
                _MemberRow(trip: trip, member: declined[i]),
          ),
        ],
      ],
    );
  }
}

class _MemberRow extends ConsumerWidget {
  const _MemberRow({required this.trip, required this.member});
  final Trip trip;
  final TripMember member;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final user = ref.watch(userByIdProvider(member.userId));
    final me = ref.watch(currentUserIdProvider);
    final isMe = member.userId == me;
    final balance = member.isActive
        ? ref
              .watch(tripBalancesProvider(trip.id))
              .where((b) => b.userId == member.userId)
              .firstOrNull
        : null;

    final subtitle = switch (member.status) {
      MembershipStatus.active =>
        'Joined ${Dates.day(member.joinedAt ?? member.createdAt)}',
      MembershipStatus.invited => 'Invited ${Dates.relative(member.createdAt)}',
      MembershipStatus.requested =>
        'Requested ${Dates.relative(member.createdAt)}',
      MembershipStatus.declined => 'Declined',
    };

    return ListTile(
      contentPadding: const EdgeInsets.symmetric(horizontal: 20, vertical: 2),
      onTap: () => context.push(AppRoutes.member(trip.id, member.id)),
      leading: UserAvatar(user: user, size: 44),
      title: Row(
        children: [
          Flexible(
            child: Text(
              isMe ? '${user?.name ?? 'You'} (you)' : (user?.name ?? 'Unknown'),
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: context.text.titleSmall,
            ),
          ),
          const SizedBox(width: 6),
          if (member.isActive)
            RoleBadge(member.role)
          else
            MembershipBadge(member.status),
        ],
      ),
      subtitle: Text(subtitle, style: context.text.bodySmall),
      trailing: balance == null
          ? const Icon(LucideIcons.chevronRight, size: 18)
          : AmountText(balance.netCents, style: context.text.labelLarge),
    );
  }
}
