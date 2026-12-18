import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../../../app/routes.dart';
import '../../../core/theme/app_colors.dart';
import '../../../core/utils/formatters.dart';
import '../../../core/widgets/common.dart';
import '../../../core/widgets/visuals.dart';
import '../../../data/models/app_notification.dart';
import '../../../core/widgets/feedback.dart';
import '../../../data/backend/backend.dart';
import '../../../data/repositories/selectors.dart';

class NotificationTile extends ConsumerWidget {
  const NotificationTile({
    super.key,
    required this.notification,
    this.dense = false,
  });

  final AppNotification notification;
  final bool dense;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final n = notification;
    final visual = n.type.visual;
    return Material(
      color: n.isRead || dense
          ? Colors.transparent
          : context.colors.primary.withValues(alpha: 0.05),
      child: InkWell(
        onTap: () {
          if (!n.isRead) {
            reportFailure(
              context,
              ref.read(backendProvider).markNotificationRead(n.id),
            );
          }
          // A tour reminder opens its trip straight away (when the trip is
          // still in the user's list); everything else opens its details.
          final tripId = n.tripId;
          if (n.type == NotificationType.reminder &&
              tripId != null &&
              ref.read(tripByIdProvider(tripId)) != null) {
            context.push(AppRoutes.trip(tripId));
          } else {
            context.push(AppRoutes.notification(n.id));
          }
        },
        child: Padding(
          padding: EdgeInsets.symmetric(
            horizontal: 20,
            vertical: dense ? 8 : 12,
          ),
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              IconBox(
                icon: visual.icon,
                color: visual.color,
                size: dense ? 38 : 44,
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      children: [
                        Expanded(
                          child: Text(
                            n.title,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: context.text.titleSmall?.copyWith(
                              fontWeight: n.isRead
                                  ? FontWeight.w600
                                  : FontWeight.w800,
                            ),
                          ),
                        ),
                        const SizedBox(width: 8),
                        Text(
                          Dates.relative(n.createdAt),
                          style: context.text.labelSmall?.copyWith(
                            color: context.palette.muted,
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 3),
                    Text(
                      n.body,
                      maxLines: dense ? 1 : 2,
                      overflow: TextOverflow.ellipsis,
                      style: context.text.bodySmall?.copyWith(
                        color: context.palette.muted,
                      ),
                    ),
                  ],
                ),
              ),
              if (!n.isRead) ...[
                const SizedBox(width: 8),
                Padding(
                  padding: const EdgeInsets.only(top: 6),
                  child: Container(
                    width: 9,
                    height: 9,
                    decoration: const BoxDecoration(
                      color: AppColors.accent,
                      shape: BoxShape.circle,
                    ),
                  ),
                ),
              ],
            ],
          ),
        ),
      ),
    );
  }
}
