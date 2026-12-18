import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:material_ui/material_ui.dart';

import '../../core/theme/app_colors.dart';
import '../../core/widgets/common.dart';
import '../../core/widgets/feedback.dart';
import '../../core/widgets/states.dart';
import '../../data/models/app_notification.dart';
import '../../data/backend/backend.dart';
import '../../data/repositories/repositories.dart';
import '../../data/repositories/selectors.dart';
import 'widgets/notification_tile.dart';

/// Filter options: null type = all, 'unread' handled separately.
enum _Filter {
  all('All'),
  unread('Unread'),
  invitations('Invitations'),
  requests('Join requests'),
  members('Members'),
  expenses('Expenses'),
  itinerary('Itinerary'),
  settlements('Settlements'),
  reminders('Reminders');

  const _Filter(this.label);
  final String label;

  bool matches(AppNotification n) => switch (this) {
    _Filter.all => true,
    _Filter.unread => !n.isRead,
    _Filter.invitations => n.type == NotificationType.invitation,
    _Filter.requests => n.type == NotificationType.joinRequest,
    _Filter.members => n.type == NotificationType.member,
    _Filter.expenses => n.type == NotificationType.expense,
    _Filter.itinerary => n.type == NotificationType.itinerary,
    _Filter.settlements => n.type == NotificationType.settlement,
    _Filter.reminders => n.type == NotificationType.reminder,
  };
}

class NotificationsScreen extends ConsumerStatefulWidget {
  const NotificationsScreen({super.key});

  @override
  ConsumerState<NotificationsScreen> createState() =>
      _NotificationsScreenState();
}

class _NotificationsScreenState extends ConsumerState<NotificationsScreen> {
  _Filter _filter = _Filter.all;

  Future<void> _clearAll() async {
    final ok = await showConfirmDialog(
      context,
      title: 'Clear all notifications?',
      message: 'This removes every notification.',
      confirmLabel: 'Clear all',
      destructive: true,
    );
    if (!ok || !mounted) return;
    await runWithProgress(
      context,
      () => ref.read(backendProvider).clearNotifications(),
      label: 'Clearing…',
      success: 'Notifications cleared',
    );
  }

  @override
  Widget build(BuildContext context) {
    final all = ref.watch(notificationsProvider);
    final unread = ref.watch(unreadNotificationCountProvider);
    final items = all.where(_filter.matches).toList();
    final backend = ref.read(backendProvider);

    return Scaffold(
      appBar: AppBar(
        title: const Text('Notifications'),
        actions: [
          if (unread > 0)
            TextButton.icon(
              onPressed: () {
                reportFailure(context, backend.markAllNotificationsRead());
                showSuccess(context, 'All notifications marked as read');
              },
              icon: const Icon(LucideIcons.checkCheck, size: 18),
              label: const Text('Mark all read'),
            ),
          PopupMenuButton<String>(
            tooltip: 'More options',
            icon: const Icon(LucideIcons.ellipsisVertical),
            onSelected: (v) {
              if (v == 'clear') _clearAll();
            },
            itemBuilder: (_) => [
              PopupMenuItem(
                value: 'clear',
                enabled: all.isNotEmpty,
                child: const Text('Clear all'),
              ),
            ],
          ),
        ],
      ),
      body: Column(
        children: [
          const SizedBox(height: 4),
          FilterChipsRow<_Filter>(
            options: _Filter.values,
            selected: _filter,
            labelOf: (f) => f == _Filter.unread && unread > 0
                ? 'Unread ($unread)'
                : f.label,
            onSelected: (f) => setState(() => _filter = f),
          ),
          const SizedBox(height: 8),
          Expanded(
            child: items.isEmpty
                ? EmptyState(
                    icon: LucideIcons.bellOff,
                    title: _filter == _Filter.all
                        ? "You're all caught up"
                        : 'Nothing here',
                    message: _filter == _Filter.all
                        ? 'Invitations, expenses and trip updates will show '
                              'up here.'
                        : 'No ${_filter.label.toLowerCase()} notifications.',
                  )
                : RefreshIndicator(
                    onRefresh: () => ref.read(backendProvider).refresh(),
                    child: ListView.separated(
                      padding: const EdgeInsets.only(bottom: 24),
                      itemCount: items.length + 1,
                      separatorBuilder: (_, i) => i == 0
                          ? const SizedBox.shrink()
                          : const Divider(indent: 76),
                      itemBuilder: (context, i) {
                        if (i == 0) {
                          return Padding(
                            padding: const EdgeInsets.fromLTRB(20, 0, 20, 8),
                            child: Text(
                              'Swipe left to delete · long-press to toggle read',
                              style: context.text.labelSmall?.copyWith(
                                color: context.palette.muted,
                              ),
                            ),
                          );
                        }
                        final n = items[i - 1];
                        return Dismissible(
                          key: ValueKey(n.id),
                          direction: DismissDirection.endToStart,
                          background: Container(
                            alignment: Alignment.centerRight,
                            padding: const EdgeInsets.only(right: 24),
                            color: context.palette.negativeContainer,
                            child: Icon(
                              LucideIcons.trash2,
                              color: context.palette.negative,
                            ),
                          ),
                          onDismissed: (_) {
                            reportFailure(
                              context,
                              backend.deleteNotification(n.id),
                            );
                            showInfo(context, 'Notification deleted');
                          },
                          child: GestureDetector(
                            onLongPress: () {
                              reportFailure(
                                context,
                                backend.markNotificationRead(
                                  n.id,
                                  read: !n.isRead,
                                ),
                              );
                              showInfo(
                                context,
                                n.isRead
                                    ? 'Marked as unread'
                                    : 'Marked as read',
                              );
                            },
                            child: NotificationTile(notification: n),
                          ),
                        );
                      },
                    ),
                  ),
          ),
        ],
      ),
    );
  }
}
