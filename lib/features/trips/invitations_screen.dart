import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:material_ui/material_ui.dart';

import '../../app/routes.dart';
import '../../core/theme/app_colors.dart';
import '../../core/utils/formatters.dart';
import '../../core/widgets/badges.dart';
import '../../core/widgets/common.dart';
import '../../core/widgets/feedback.dart';
import '../../core/widgets/states.dart';
import '../../core/widgets/user_avatar.dart';
import '../../data/models/trip_member.dart';
import '../../data/backend/backend.dart';
import '../../data/repositories/repositories.dart';
import '../../data/repositories/selectors.dart';
import 'widgets/trip_card.dart';

/// The current user's invitations (received) and join requests (sent).
class InvitationsScreen extends ConsumerWidget {
  const InvitationsScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final me = ref.watch(currentUserIdProvider);
    final invites = ref.watch(myInvitationsProvider);
    final sent = ref
        .watch(membersProvider)
        .where((m) => m.userId == me && m.status == MembershipStatus.requested)
        .toList();

    return DefaultTabController(
      length: 2,
      child: Scaffold(
        appBar: AppBar(
          title: const Text('Invitations & requests'),
          bottom: TabBar(
            tabs: [
              Tab(text: 'Invitations (${invites.length})'),
              Tab(text: 'My requests (${sent.length})'),
            ],
          ),
        ),
        body: TabBarView(
          children: [
            invites.isEmpty
                ? const EmptyState(
                    icon: LucideIcons.mailCheck,
                    title: 'No invitations',
                    message:
                        'When someone invites you to a trip it will appear '
                        'here.',
                  )
                : ListView.separated(
                    padding: const EdgeInsets.all(20),
                    itemCount: invites.length,
                    separatorBuilder: (_, _) => const SizedBox(height: 14),
                    itemBuilder: (_, i) => _InvitationCard(member: invites[i]),
                  ),
            sent.isEmpty
                ? EmptyState(
                    icon: LucideIcons.send,
                    title: 'No pending requests',
                    message: 'Find a public trip in Explore and ask to join.',
                    actionLabel: 'Explore trips',
                    onAction: () => context.go(AppRoutes.explore),
                  )
                : ListView.separated(
                    padding: const EdgeInsets.all(20),
                    itemCount: sent.length,
                    separatorBuilder: (_, _) => const SizedBox(height: 12),
                    itemBuilder: (context, i) {
                      final trip = ref.watch(tripByIdProvider(sent[i].tripId));
                      if (trip == null) return const SizedBox.shrink();
                      return TripListTile(
                        trip: trip,
                        onTap: () =>
                            context.push(AppRoutes.exploreTrip(trip.id)),
                        trailing: const MembershipBadge(
                          MembershipStatus.requested,
                        ),
                      );
                    },
                  ),
          ],
        ),
      ),
    );
  }
}

class _InvitationCard extends ConsumerStatefulWidget {
  const _InvitationCard({required this.member});
  final TripMember member;

  @override
  ConsumerState<_InvitationCard> createState() => _InvitationCardState();
}

class _InvitationCardState extends ConsumerState<_InvitationCard> {
  bool _busy = false;

  Future<void> _respond(bool accept) async {
    if (_busy) return;
    setState(() => _busy = true);
    final backend = ref.read(backendProvider);
    try {
      await backend.respondToInvitation(widget.member, accept: accept);
    } on BackendFailure catch (e) {
      if (!mounted) return;
      setState(() => _busy = false);
      showError(context, e.message);
      return;
    }
    if (!mounted) return;
    if (accept) {
      showSuccess(context, savedMessage(backend, 'Invitation accepted'));
      context.push(AppRoutes.trip(widget.member.tripId));
    } else {
      showInfo(context, 'Invitation declined');
    }
  }

  @override
  Widget build(BuildContext context) {
    final m = widget.member;
    final trip = ref.watch(tripByIdProvider(m.tripId));
    final inviter = m.invitedBy == null
        ? null
        : ref.watch(userByIdProvider(m.invitedBy!));
    if (trip == null) return const SizedBox.shrink();

    return AppCard(
      padding: const EdgeInsets.all(14),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              UserAvatar(user: inviter, size: 36),
              const SizedBox(width: 10),
              Expanded(
                child: Text.rich(
                  TextSpan(
                    children: [
                      TextSpan(
                        text: inviter?.name ?? 'Someone',
                        style: const TextStyle(fontWeight: FontWeight.w700),
                      ),
                      const TextSpan(text: ' invited you'),
                    ],
                  ),
                ),
              ),
              Text(
                Dates.relative(m.createdAt),
                style: context.text.labelSmall?.copyWith(
                  color: context.palette.muted,
                ),
              ),
            ],
          ),
          if (m.message.isNotEmpty) ...[
            const SizedBox(height: 10),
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
          const SizedBox(height: 12),
          TripListTile(
            trip: trip,
            onTap: () => context.push(AppRoutes.exploreTrip(trip.id)),
          ),
          const SizedBox(height: 12),
          Row(
            children: [
              Expanded(
                child: OutlinedButton(
                  onPressed: _busy ? null : () => _respond(false),
                  child: const Text('Decline'),
                ),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: LoadingButton(
                  label: 'Accept',
                  loading: _busy,
                  onPressed: () => _respond(true),
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }
}
