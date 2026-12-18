import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:material_ui/material_ui.dart';

import '../../app/not_found_screen.dart';
import '../../app/routes.dart';
import '../../core/theme/app_colors.dart';
import '../../core/utils/formatters.dart';
import '../../core/widgets/badges.dart';
import '../../core/widgets/common.dart';
import '../../core/widgets/feedback.dart';
import '../../core/widgets/user_avatar.dart';
import '../../data/models/trip_member.dart';
import '../../data/backend/backend.dart';
import '../../data/repositories/selectors.dart';

/// A member's profile within a trip, plus management actions for
/// owners/admins (change role, remove, approve/decline, cancel invite).
class MemberDetailsScreen extends ConsumerWidget {
  const MemberDetailsScreen({
    super.key,
    required this.tripId,
    required this.memberId,
  });

  final String tripId;
  final String memberId;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final member = ref
        .watch(tripMembershipsProvider(tripId))
        .where((m) => m.id == memberId)
        .firstOrNull;
    if (member == null) {
      return const NotFoundScreen(
        title: 'Member not found',
        message: 'They may have left or been removed from this trip.',
      );
    }
    final user = ref.watch(userByIdProvider(member.userId));
    final myRole = ref.watch(myRoleProvider(tripId));
    final me = ref.watch(currentUserIdProvider);
    final isMe = member.userId == me;
    final balance = ref
        .watch(tripBalancesProvider(tripId))
        .where((b) => b.userId == member.userId)
        .firstOrNull;
    final expensesPaid = ref
        .watch(tripExpensesProvider(tripId))
        .where((e) => e.paidBy == member.userId)
        .length;

    final canManage =
        myRole != null &&
        myRole.canManageMembers &&
        !isMe &&
        member.role != TripRole.owner;
    final canChangeRole = myRole == TripRole.owner && !isMe && member.isActive;
    final backend = ref.read(backendProvider);

    Future<void> changeRole() async {
      final role = await showModalBottomSheet<TripRole>(
        context: context,
        builder: (context) => SafeArea(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Padding(
                padding: const EdgeInsets.fromLTRB(24, 0, 24, 8),
                child: Text('Change role', style: context.text.titleLarge),
              ),
              for (final r in [TripRole.admin, TripRole.member])
                ListTile(
                  contentPadding: const EdgeInsets.symmetric(horizontal: 24),
                  leading: RoleBadge(r),
                  title: Text(r == TripRole.admin ? 'Admin' : 'Member'),
                  subtitle: Text(
                    r == TripRole.admin
                        ? 'Can edit the trip and manage members'
                        : 'Can view and add expenses and activities',
                  ),
                  trailing: member.role == r
                      ? Icon(LucideIcons.check, color: context.colors.primary)
                      : null,
                  onTap: () => Navigator.pop(context, r),
                ),
              const SizedBox(height: 8),
            ],
          ),
        ),
      );
      if (role == null || role == member.role || !context.mounted) return;
      await runWithProgress(
        context,
        () => backend.changeMemberRole(member, role),
        success: '${user?.name} is now ${role.label.toLowerCase()}',
      );
    }

    Future<void> remove() async {
      if (balance != null && balance.netCents != 0) {
        final proceed = await showConfirmDialog(
          context,
          title: 'Open balance',
          message:
              '${user?.name} still has a balance of '
              '${Money.format(balance.netCents, signed: true)}. Removing them '
              'now can make the trip totals confusing. Remove anyway?',
          confirmLabel: 'Remove anyway',
          destructive: true,
        );
        if (!proceed) return;
      } else {
        final ok = await showConfirmDialog(
          context,
          title: 'Remove ${user?.name ?? 'member'}?',
          message: 'They will lose access to this trip.',
          confirmLabel: 'Remove',
          destructive: true,
        );
        if (!ok) return;
      }
      if (!context.mounted) return;
      final router = GoRouter.of(context);
      final removed = await runWithProgress(
        context,
        () => backend.removeMember(member),
        label: 'Removing…',
        success: '${user?.name ?? 'Member'} removed from the trip',
      );
      if (removed) router.pop();
    }

    return Scaffold(
      appBar: AppBar(title: Text(isMe ? 'You' : 'Member')),
      body: ListView(
        padding: const EdgeInsets.fromLTRB(20, 8, 20, 32),
        children: [
          Center(child: UserAvatar(user: user, size: 96)),
          const SizedBox(height: 12),
          Center(
            child: Text(
              user?.name ?? 'Unknown',
              style: context.text.headlineSmall,
            ),
          ),
          const SizedBox(height: 6),
          Center(
            child: Wrap(
              spacing: 6,
              children: [
                if (member.isActive) RoleBadge(member.role),
                MembershipBadge(member.status),
              ],
            ),
          ),
          if (user?.bio.isNotEmpty == true) ...[
            const SizedBox(height: 12),
            Text(
              user!.bio,
              textAlign: TextAlign.center,
              style: context.text.bodyMedium?.copyWith(
                color: context.palette.muted,
              ),
            ),
          ],
          const SizedBox(height: 20),
          if (balance != null) ...[
            Row(
              children: [
                Expanded(
                  child: StatTile(
                    label: 'Paid',
                    value: Money.format(balance.paidCents),
                    caption:
                        '$expensesPaid expense${expensesPaid == 1 ? '' : 's'}',
                  ),
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: StatTile(
                    label: 'Share',
                    value: Money.format(balance.shareCents),
                    color: AppColors.accent,
                  ),
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: StatTile(
                    label: balance.netCents >= 0 ? 'Gets back' : 'Owes',
                    value: Money.format(balance.netCents.abs()),
                    color: balance.netCents >= 0
                        ? context.palette.positive
                        : context.palette.negative,
                  ),
                ),
              ],
            ),
            const SizedBox(height: 16),
          ],
          AppCard(
            padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
            child: Column(
              children: [
                InfoRow(
                  icon: LucideIcons.mail,
                  label: 'Email',
                  value: user?.email ?? '-',
                ),
                if (user?.phone.isNotEmpty == true)
                  InfoRow(
                    icon: LucideIcons.phone,
                    label: 'Phone',
                    value: user!.phone,
                  ),
                InfoRow(
                  icon: LucideIcons.calendarDays,
                  label: member.isActive ? 'Joined' : 'Since',
                  value: Dates.day(member.joinedAt ?? member.createdAt),
                ),
                if (member.message.isNotEmpty)
                  InfoRow(
                    icon: LucideIcons.messageSquare,
                    label: 'Message',
                    value: member.message,
                  ),
              ],
            ),
          ),
          const SizedBox(height: 20),
          if (member.isActive &&
              balance != null &&
              balance.netCents != 0 &&
              !isMe)
            OutlinedButton.icon(
              onPressed: () => context.push(
                AppRoutes.recordSettlement(
                  tripId,
                  from: balance.netCents < 0 ? member.userId : me,
                  to: balance.netCents < 0 ? me : member.userId,
                ),
              ),
              icon: const Icon(LucideIcons.handCoins, size: 18),
              label: const Text('Record a payment with them'),
            ),
          if (canManage || canChangeRole) ...[
            const SizedBox(height: 20),
            Text('Manage', style: context.text.titleMedium),
            const SizedBox(height: 8),
            AppCard(
              padding: const EdgeInsets.symmetric(vertical: 4),
              child: Column(
                children: [
                  if (member.status == MembershipStatus.requested) ...[
                    ListTile(
                      leading: Icon(
                        LucideIcons.userCheck,
                        color: context.palette.positive,
                      ),
                      title: const Text('Approve join request'),
                      onTap: () => runWithProgress(
                        context,
                        () => backend.reviewJoinRequest(member, approve: true),
                        success: '${user?.name} added to the trip',
                      ),
                    ),
                    ListTile(
                      leading: Icon(
                        LucideIcons.userX,
                        color: context.palette.negative,
                      ),
                      title: const Text('Reject join request'),
                      onTap: () => runWithProgress(
                        context,
                        () => backend.reviewJoinRequest(member, approve: false),
                        success: 'Request rejected',
                      ),
                    ),
                  ],
                  if (canChangeRole)
                    ListTile(
                      leading: const Icon(LucideIcons.userCog),
                      title: const Text('Change role'),
                      subtitle: Text('Currently ${member.role.label}'),
                      trailing: const Icon(LucideIcons.chevronRight, size: 18),
                      onTap: changeRole,
                    ),
                  if (canManage && member.status == MembershipStatus.invited)
                    ListTile(
                      leading: Icon(
                        LucideIcons.mailX,
                        color: context.palette.negative,
                      ),
                      title: Text(
                        'Cancel invitation',
                        style: TextStyle(color: context.palette.negative),
                      ),
                      onTap: () async {
                        final router = GoRouter.of(context);
                        final done = await runWithProgress(
                          context,
                          () => backend.revokeInvitation(member),
                          label: 'Cancelling…',
                          success: 'Invitation cancelled',
                        );
                        if (done) router.pop();
                      },
                    ),
                  if (canManage && member.isActive)
                    ListTile(
                      leading: Icon(
                        LucideIcons.userMinus,
                        color: context.palette.negative,
                      ),
                      title: Text(
                        'Remove from trip',
                        style: TextStyle(color: context.palette.negative),
                      ),
                      onTap: remove,
                    ),
                ],
              ),
            ),
          ],
        ],
      ),
    );
  }
}
