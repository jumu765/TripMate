import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:material_ui/material_ui.dart';

import '../../core/theme/app_colors.dart';
import '../../core/utils/formatters.dart';
import '../../core/widgets/common.dart';
import '../../core/widgets/feedback.dart';
import '../../core/widgets/states.dart';
import '../../core/widgets/user_avatar.dart';
import '../../data/models/trip_member.dart';
import '../../data/backend/backend.dart';
import '../../data/repositories/selectors.dart';

/// Owner/admin view to approve or reject join requests and track invites.
class JoinRequestsScreen extends ConsumerWidget {
  const JoinRequestsScreen({super.key, required this.tripId});
  final String tripId;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final role = ref.watch(myRoleProvider(tripId));
    final trip = ref.watch(tripByIdProvider(tripId));
    final all = ref.watch(tripMembershipsProvider(tripId));
    final requests = all
        .where((m) => m.status == MembershipStatus.requested)
        .toList();
    final invites = all
        .where((m) => m.status == MembershipStatus.invited)
        .toList();

    if (role == null || !role.canManageMembers) {
      return Scaffold(
        appBar: AppBar(title: const Text('Join requests')),
        body: const EmptyState(
          icon: LucideIcons.lock,
          title: 'Not allowed',
          message: 'Only the trip owner and admins can review requests.',
        ),
      );
    }

    return DefaultTabController(
      length: 2,
      child: Scaffold(
        appBar: AppBar(
          title: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              const Text('Requests & invitations'),
              if (trip != null)
                Text(
                  trip.title,
                  style: context.text.labelMedium?.copyWith(
                    color: context.palette.muted,
                  ),
                ),
            ],
          ),
          bottom: TabBar(
            tabs: [
              Tab(text: 'Join requests (${requests.length})'),
              Tab(text: 'Sent invites (${invites.length})'),
            ],
          ),
        ),
        body: TabBarView(
          children: [
            requests.isEmpty
                ? const EmptyState(
                    icon: LucideIcons.inbox,
                    title: 'No pending requests',
                    message:
                        'When someone asks to join this trip from Explore, '
                        'you can approve or reject them here.',
                  )
                : ListView.separated(
                    padding: const EdgeInsets.all(20),
                    itemCount: requests.length,
                    separatorBuilder: (_, _) => const SizedBox(height: 12),
                    itemBuilder: (_, i) => _RequestCard(member: requests[i]),
                  ),
            invites.isEmpty
                ? const EmptyState(
                    icon: LucideIcons.send,
                    title: 'No pending invitations',
                    message: 'Invitations you send will appear here.',
                  )
                : ListView.separated(
                    padding: const EdgeInsets.all(20),
                    itemCount: invites.length,
                    separatorBuilder: (_, _) => const SizedBox(height: 12),
                    itemBuilder: (_, i) => _InviteCard(member: invites[i]),
                  ),
          ],
        ),
      ),
    );
  }
}

class _RequestCard extends ConsumerStatefulWidget {
  const _RequestCard({required this.member});
  final TripMember member;

  @override
  ConsumerState<_RequestCard> createState() => _RequestCardState();
}

class _RequestCardState extends ConsumerState<_RequestCard> {
  bool _busy = false;

  Future<void> _decide(bool approve) async {
    if (!approve) {
      final ok = await showConfirmDialog(
        context,
        title: 'Reject this request?',
        message: 'They can send a new request later.',
        confirmLabel: 'Reject',
        destructive: true,
      );
      if (!ok) return;
    }
    if (_busy || !mounted) return;
    final name =
        ref.read(userByIdProvider(widget.member.userId))?.name ?? 'Member';
    setState(() => _busy = true);
    try {
      await ref
          .read(backendProvider)
          .reviewJoinRequest(widget.member, approve: approve);
    } on BackendFailure catch (e) {
      if (!mounted) return;
      setState(() => _busy = false);
      showError(context, e.message);
      return;
    }
    if (!mounted) return;
    approve
        ? showSuccess(context, '$name approved and added to the trip')
        : showInfo(context, '$name\'s request was rejected');
  }

  @override
  Widget build(BuildContext context) {
    final m = widget.member;
    final user = ref.watch(userByIdProvider(m.userId));
    return AppCard(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              UserAvatar(user: user, size: 46),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      user?.name ?? 'Unknown',
                      style: context.text.titleSmall,
                    ),
                    Text(
                      'Requested ${Dates.relative(m.createdAt)}',
                      style: context.text.bodySmall?.copyWith(
                        color: context.palette.muted,
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),
          if (m.message.isNotEmpty) ...[
            const SizedBox(height: 12),
            Container(
              width: double.infinity,
              padding: const EdgeInsets.all(12),
              decoration: BoxDecoration(
                color: context.palette.surfaceAlt,
                borderRadius: BorderRadius.circular(12),
              ),
              child: Text('"${m.message}"', style: context.text.bodyMedium),
            ),
          ],
          const SizedBox(height: 14),
          Row(
            children: [
              Expanded(
                child: OutlinedButton.icon(
                  onPressed: _busy ? null : () => _decide(false),
                  icon: const Icon(LucideIcons.x, size: 16),
                  label: const Text('Reject'),
                ),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: LoadingButton(
                  label: 'Approve',
                  icon: LucideIcons.check,
                  loading: _busy,
                  onPressed: () => _decide(true),
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }
}

class _InviteCard extends ConsumerWidget {
  const _InviteCard({required this.member});
  final TripMember member;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final user = ref.watch(userByIdProvider(member.userId));
    final inviter = member.invitedBy == null
        ? null
        : ref.watch(userByIdProvider(member.invitedBy!));
    return AppCard(
      child: Row(
        children: [
          UserAvatar(user: user, size: 44),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(user?.name ?? 'Unknown', style: context.text.titleSmall),
                Text(
                  'Invited ${Dates.relative(member.createdAt)}'
                  '${inviter == null ? '' : ' by ${firstNameOf(inviter.name)}'} · as ${member.role.label}',
                  style: context.text.bodySmall?.copyWith(
                    color: context.palette.muted,
                  ),
                ),
              ],
            ),
          ),
          TextButton(
            onPressed: () async {
              final ok = await showConfirmDialog(
                context,
                title: 'Cancel invitation?',
                message:
                    '${user?.name ?? 'This person'} will no longer be able to join with this invite.',
                confirmLabel: 'Cancel invite',
                cancelLabel: 'Keep',
                destructive: true,
              );
              if (!ok || !context.mounted) return;
              await runWithProgress(
                context,
                () => ref.read(backendProvider).revokeInvitation(member),
                label: 'Cancelling…',
                success: 'Invitation cancelled',
              );
            },
            child: const Text('Cancel'),
          ),
        ],
      ),
    );
  }
}
