import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:material_ui/material_ui.dart';

import '../../app/not_found_screen.dart';
import '../../app/routes.dart';
import '../../core/theme/app_colors.dart';
import '../../core/utils/formatters.dart';
import '../../core/widgets/common.dart';
import '../../core/widgets/feedback.dart';
import '../../core/widgets/user_avatar.dart';
import '../../core/widgets/visuals.dart';
import '../../data/models/app_notification.dart';
import '../../data/backend/backend.dart';
import '../../data/repositories/repositories.dart';
import '../../data/repositories/selectors.dart';

class NotificationDetailsScreen extends ConsumerWidget {
  const NotificationDetailsScreen({super.key, required this.id});
  final String id;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final n = ref
        .watch(notificationsProvider)
        .where((x) => x.id == id)
        .firstOrNull;
    if (n == null) {
      return const NotFoundScreen(
        title: 'Notification not found',
        message: 'It may have been deleted.',
      );
    }
    final trip = n.tripId == null
        ? null
        : ref.watch(tripByIdProvider(n.tripId!));
    final actor = n.actorId == null
        ? null
        : ref.watch(userByIdProvider(n.actorId!));
    final visual = n.type.visual;
    final backend = ref.read(backendProvider);

    // The most useful next step for each kind of notification.
    final managesTrip =
        trip != null &&
        (ref.watch(myRoleProvider(trip.id))?.canManageMembers ?? false);
    final (String, String)? action = switch (n.type) {
      _ when n.kind == 'booking' && managesTrip => (
        'Review bookings',
        AppRoutes.tripBookings(trip.id),
      ),
      _ when n.kind == 'booking' => ('View my bookings', AppRoutes.myBookings),
      _ when n.kind == 'tour_shared' && trip != null => (
        'View tour',
        AppRoutes.exploreTrip(trip.id),
      ),
      NotificationType.reminder when trip != null => (
        'Open trip',
        AppRoutes.trip(trip.id),
      ),
      NotificationType.invitation => ('View invitation', AppRoutes.invitations),
      NotificationType.joinRequest when trip != null => (
        'Review join requests',
        AppRoutes.joinRequests(trip.id),
      ),
      NotificationType.message when trip != null => (
        'Open group chat',
        AppRoutes.trip(trip.id, tab: 'chat'),
      ),
      NotificationType.member when trip != null => (
        'Open members',
        AppRoutes.trip(trip.id, tab: 'members'),
      ),
      NotificationType.expense when trip != null => (
        'Open trip expenses',
        AppRoutes.trip(trip.id, tab: 'expenses'),
      ),
      NotificationType.itinerary when trip != null => (
        'Open itinerary',
        AppRoutes.trip(trip.id, tab: 'itinerary'),
      ),
      NotificationType.settlement when trip != null => (
        'Open settlements',
        AppRoutes.trip(trip.id, tab: 'settlements'),
      ),
      _ => null,
    };

    return Scaffold(
      appBar: AppBar(
        title: Text(n.type.label),
        actions: [
          IconButton(
            tooltip: 'Mark as unread',
            icon: const Icon(LucideIcons.mail),
            onPressed: () {
              reportFailure(
                context,
                backend.markNotificationRead(n.id, read: false),
              );
              showInfo(context, 'Marked as unread');
              context.pop();
            },
          ),
          IconButton(
            tooltip: 'Delete',
            icon: const Icon(LucideIcons.trash2),
            onPressed: () async {
              final ok = await showConfirmDialog(
                context,
                title: 'Delete notification?',
                message: 'This only removes it from your notification list.',
                confirmLabel: 'Delete',
                destructive: true,
              );
              if (!ok || !context.mounted) return;
              reportFailure(context, backend.deleteNotification(n.id));
              context.pop();
            },
          ),
        ],
      ),
      body: ListView(
        padding: const EdgeInsets.all(20),
        children: [
          IconBox(icon: visual.icon, color: visual.color, size: 60),
          const SizedBox(height: 18),
          Text(n.title, style: context.text.headlineSmall),
          const SizedBox(height: 6),
          Text(
            '${Dates.weekday(n.createdAt)} at ${Dates.time(n.createdAt)}',
            style: context.text.bodySmall?.copyWith(
              color: context.palette.muted,
            ),
          ),
          const SizedBox(height: 18),
          Text(n.body, style: context.text.bodyLarge?.copyWith(height: 1.5)),
          const SizedBox(height: 24),
          if (actor != null)
            AppCard(
              child: Row(
                children: [
                  UserAvatar(user: actor, size: 40),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(actor.name, style: context.text.titleSmall),
                        Text(
                          actor.email,
                          style: context.text.bodySmall?.copyWith(
                            color: context.palette.muted,
                          ),
                        ),
                      ],
                    ),
                  ),
                ],
              ),
            ),
          if (trip != null) ...[
            const SizedBox(height: 12),
            AppCard(
              onTap: () => context.push(AppRoutes.trip(trip.id)),
              child: Row(
                children: [
                  IconBox(
                    icon: trip.category.icon,
                    color: context.colors.primary,
                    size: 40,
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(trip.title, style: context.text.titleSmall),
                        Text(
                          Dates.range(trip.startDate, trip.endDate),
                          style: context.text.bodySmall?.copyWith(
                            color: context.palette.muted,
                          ),
                        ),
                      ],
                    ),
                  ),
                  const Icon(LucideIcons.chevronRight, size: 18),
                ],
              ),
            ),
          ],
          if (action != null) ...[
            const SizedBox(height: 24),
            FilledButton(
              onPressed: () => context.push(action.$2),
              child: Text(action.$1),
            ),
          ],
        ],
      ),
    );
  }
}
