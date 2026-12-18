import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:material_ui/material_ui.dart';

import '../../../core/theme/app_colors.dart';
import '../../../core/theme/app_theme.dart';
import '../../../core/utils/formatters.dart';
import '../../../core/widgets/badges.dart';
import '../../../core/widgets/trip_cover.dart';
import '../../../core/widgets/user_avatar.dart';
import '../../../core/widgets/visuals.dart';
import '../../../data/models/trip.dart';
import '../../../data/models/trip_member.dart';
import '../../../data/repositories/selectors.dart';

/// Full-width trip card with cover art. Used in Explore and My Trips.
class TripCard extends ConsumerWidget {
  const TripCard({
    super.key,
    required this.trip,
    required this.onTap,
    this.showJoinStatus = false,
    this.onOpenChat,
  });

  final Trip trip;
  final VoidCallback onTap;

  /// Shows a "Group chat" shortcut (with unread count) for active members.
  final VoidCallback? onOpenChat;

  /// Show the current user's join status (for Explore).
  final bool showJoinStatus;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final members = ref.watch(activeMembersProvider(trip.id));
    final owner = ref.watch(userByIdProvider(trip.ownerId));
    final mine = ref.watch(myMembershipProvider(trip.id));

    return Card(
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        onTap: onTap,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            TripCover(
              trip: trip,
              height: 150,
              child: Padding(
                padding: const EdgeInsets.all(12),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Expanded(
                          child: Wrap(
                            spacing: 6,
                            runSpacing: 4,
                            children: [
                              TripStatusBadge(trip.status, onImage: true),
                              TripVisibilityBadge(
                                trip.visibility,
                                onImage: true,
                              ),
                            ],
                          ),
                        ),
                        const SizedBox(width: 6),
                        _CategoryTag(trip.category),
                      ],
                    ),
                    const Spacer(),
                    Text(
                      trip.title,
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                      style: context.text.titleLarge?.copyWith(
                        color: Colors.white,
                      ),
                    ),
                  ],
                ),
              ),
            ),
            Padding(
              padding: const EdgeInsets.fromLTRB(14, 12, 14, 14),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  _MetaRow(icon: LucideIcons.mapPin, text: trip.destination),
                  const SizedBox(height: 6),
                  _MetaRow(
                    icon: LucideIcons.calendarDays,
                    text:
                        '${Dates.range(trip.startDate, trip.endDate)} · '
                        '${trip.durationDays} ${trip.durationDays == 1 ? 'day' : 'days'}',
                  ),
                  const SizedBox(height: 12),
                  Row(
                    children: [
                      AvatarStack(
                        userIds: members.map((m) => m.userId).toList(),
                        size: 26,
                      ),
                      const SizedBox(width: 8),
                      Expanded(
                        child: Text(
                          '${ref.watch(tripMemberCountProvider(trip.id))}/${trip.maxMembers} going'
                          '${owner == null ? '' : ' · by ${firstNameOf(owner.name)}'}',
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: context.text.bodySmall?.copyWith(
                            color: context.palette.muted,
                          ),
                        ),
                      ),
                      Column(
                        crossAxisAlignment: CrossAxisAlignment.end,
                        children: [
                          Text(
                            'Budget',
                            style: context.text.labelSmall?.copyWith(
                              color: context.palette.muted,
                            ),
                          ),
                          Text(
                            Money.format(trip.budgetCents),
                            style: context.text.titleSmall?.copyWith(
                              fontWeight: FontWeight.w800,
                            ),
                          ),
                        ],
                      ),
                    ],
                  ),
                  if (onOpenChat != null && mine != null && mine.isActive) ...[
                    const SizedBox(height: 10),
                    _ChatShortcut(
                      unread: ref.watch(tripChatUnreadProvider(trip.id)),
                      onPressed: onOpenChat!,
                    ),
                  ],
                  if (showJoinStatus) ...[
                    const SizedBox(height: 12),
                    _JoinStatusStrip(
                      membership: mine,
                      full:
                          ref.watch(tripMemberCountProvider(trip.id)) >=
                          trip.maxMembers,
                    ),
                  ],
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _ChatShortcut extends StatelessWidget {
  const _ChatShortcut({required this.unread, required this.onPressed});
  final int unread;
  final VoidCallback onPressed;

  @override
  Widget build(BuildContext context) {
    return SizedBox(
      width: double.infinity,
      child: OutlinedButton.icon(
        key: const Key('trip-card-chat'),
        onPressed: onPressed,
        icon: const Icon(LucideIcons.messagesSquare, size: 18),
        label: Text(
          unread > 0 ? 'Group chat · $unread unread' : 'Group chat',
          overflow: TextOverflow.ellipsis,
        ),
      ),
    );
  }
}

/// Compact horizontal trip card for carousels on Home.
class TripMiniCard extends ConsumerWidget {
  const TripMiniCard({
    super.key,
    required this.trip,
    required this.onTap,
    this.width = 250,
  });

  final Trip trip;
  final VoidCallback onTap;
  final double width;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final members = ref.watch(activeMembersProvider(trip.id));
    return SizedBox(
      width: width,
      child: Card(
        clipBehavior: Clip.antiAlias,
        child: InkWell(
          onTap: onTap,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              TripCover(
                trip: trip,
                height: 110,
                child: Padding(
                  padding: const EdgeInsets.all(10),
                  child: Align(
                    alignment: Alignment.topLeft,
                    child: StatusPill(
                      label: Dates.countdown(trip.startDate),
                      color: Colors.white,
                      background: Colors.black.withValues(alpha: 0.35),
                      icon: LucideIcons.clock,
                    ),
                  ),
                ),
              ),
              Padding(
                padding: const EdgeInsets.fromLTRB(12, 10, 12, 12),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      trip.title,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: context.text.titleSmall,
                    ),
                    const SizedBox(height: 4),
                    _MetaRow(
                      icon: LucideIcons.calendarDays,
                      text: Dates.range(trip.startDate, trip.endDate),
                    ),
                    const SizedBox(height: 8),
                    AvatarStack(
                      userIds: members.map((m) => m.userId).toList(),
                      size: 22,
                    ),
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

/// Dense list row: small cover thumbnail + title, place and dates.
class TripListTile extends StatelessWidget {
  const TripListTile({
    super.key,
    required this.trip,
    required this.onTap,
    this.trailing,
  });

  final Trip trip;
  final VoidCallback onTap;
  final Widget? trailing;

  @override
  Widget build(BuildContext context) {
    return Card(
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        onTap: onTap,
        child: Padding(
          padding: const EdgeInsets.all(10),
          child: Row(
            children: [
              SizedBox(
                width: 64,
                child: TripCover(
                  trip: trip,
                  height: 64,
                  showScrim: false,
                  borderRadius: BorderRadius.circular(AppRadius.md),
                ),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      trip.title,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: context.text.titleSmall,
                    ),
                    const SizedBox(height: 3),
                    _MetaRow(icon: LucideIcons.mapPin, text: trip.destination),
                    const SizedBox(height: 3),
                    _MetaRow(
                      icon: LucideIcons.calendarDays,
                      text: Dates.range(trip.startDate, trip.endDate),
                    ),
                  ],
                ),
              ),
              const SizedBox(width: 8),
              trailing ?? TripStatusBadge(trip.status),
            ],
          ),
        ),
      ),
    );
  }
}

class _MetaRow extends StatelessWidget {
  const _MetaRow({required this.icon, required this.text});
  final IconData icon;
  final String text;

  @override
  Widget build(BuildContext context) {
    return Row(
      children: [
        Icon(icon, size: 14, color: context.palette.muted),
        const SizedBox(width: 6),
        Expanded(
          child: Text(
            text,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: context.text.bodySmall?.copyWith(
              color: context.palette.muted,
            ),
          ),
        ),
      ],
    );
  }
}

class _CategoryTag extends StatelessWidget {
  const _CategoryTag(this.category);
  final TripCategory category;

  @override
  Widget build(BuildContext context) {
    return StatusPill(
      label: category.label,
      icon: category.icon,
      color: Colors.white,
      background: Colors.white.withValues(alpha: 0.22),
    );
  }
}

class _JoinStatusStrip extends StatelessWidget {
  const _JoinStatusStrip({required this.membership, required this.full});
  final TripMember? membership;
  final bool full;

  @override
  Widget build(BuildContext context) {
    final (
      IconData icon,
      String text,
      Color color,
      Color bg,
    ) = switch (membership?.status) {
      MembershipStatus.requested => (
        LucideIcons.clock,
        'Join request pending',
        context.palette.warning,
        context.palette.warningContainer,
      ),
      MembershipStatus.invited => (
        LucideIcons.mailCheck,
        "You're invited — tap to respond",
        context.palette.info,
        context.palette.infoContainer,
      ),
      MembershipStatus.declined => (
        LucideIcons.circleX,
        'Request declined',
        context.palette.negative,
        context.palette.negativeContainer,
      ),
      MembershipStatus.active => (
        LucideIcons.circleCheck,
        "You're a member",
        context.palette.positive,
        context.palette.positiveContainer,
      ),
      null when full => (
        LucideIcons.users,
        'Group is full',
        context.palette.muted,
        context.palette.surfaceAlt,
      ),
      null => (
        LucideIcons.userPlus,
        'Open to join requests',
        context.colors.primary,
        context.colors.primary.withValues(alpha: 0.1),
      ),
    };
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
      decoration: BoxDecoration(
        color: bg,
        borderRadius: BorderRadius.circular(AppRadius.sm),
      ),
      child: Row(
        children: [
          Icon(icon, size: 16, color: color),
          const SizedBox(width: 8),
          Expanded(
            child: Text(
              text,
              style: context.text.labelMedium?.copyWith(
                color: color,
                fontWeight: FontWeight.w700,
              ),
            ),
          ),
        ],
      ),
    );
  }
}
