import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:material_ui/material_ui.dart';

import '../../app/not_found_screen.dart';
import '../../app/routes.dart';
import '../../core/theme/app_colors.dart';
import '../../core/theme/app_theme.dart';
import '../../core/utils/formatters.dart';
import '../../core/widgets/common.dart';
import '../../core/widgets/feedback.dart';
import '../../core/widgets/user_avatar.dart';
import '../../core/widgets/visuals.dart';
import '../../data/backend/backend.dart';
import '../../data/repositories/selectors.dart';

class ActivityDetailsScreen extends ConsumerWidget {
  const ActivityDetailsScreen({
    super.key,
    required this.tripId,
    required this.itemId,
  });

  final String tripId;
  final String itemId;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final item = ref.watch(itineraryItemProvider(itemId));
    final trip = ref.watch(tripByIdProvider(tripId));
    if (item == null || trip == null) {
      return const NotFoundScreen(
        title: 'Activity not found',
        message: 'It may have been removed from the itinerary.',
      );
    }
    final role = ref.watch(myRoleProvider(tripId));
    final me = ref.watch(currentUserIdProvider);
    final creator = ref.watch(userByIdProvider(item.createdBy));
    final canEdit = role != null && (role.canEditTrip || item.createdBy == me);
    final visual = item.type.visual;
    final day = trip.dayNumberOf(item.startsAt);

    Future<void> delete() async {
      final ok = await showConfirmDialog(
        context,
        title: 'Delete this activity?',
        message: '"${item.title}" will be removed from the itinerary.',
        confirmLabel: 'Delete',
        destructive: true,
      );
      if (!ok || !context.mounted) return;
      final router = GoRouter.of(context);
      final deleted = await runWithProgress(
        context,
        () => ref.read(backendProvider).deleteActivity(item.id),
        label: 'Deleting…',
        success: 'Activity deleted',
      );
      if (deleted) router.pop();
    }

    return Scaffold(
      appBar: AppBar(
        title: const Text('Activity'),
        actions: [
          if (canEdit) ...[
            IconButton(
              tooltip: 'Edit',
              icon: const Icon(LucideIcons.pencil),
              onPressed: () =>
                  context.push(AppRoutes.editActivity(tripId, itemId)),
            ),
            IconButton(
              tooltip: 'Delete',
              icon: const Icon(LucideIcons.trash2),
              onPressed: delete,
            ),
          ],
        ],
      ),
      body: ListView(
        padding: const EdgeInsets.fromLTRB(20, 8, 20, 32),
        children: [
          Container(
            padding: const EdgeInsets.all(20),
            decoration: BoxDecoration(
              color: visual.color.withValues(alpha: context.isDark ? 0.2 : 0.1),
              borderRadius: BorderRadius.circular(AppRadius.lg),
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    IconBox(icon: visual.icon, color: visual.color, size: 48),
                    const SizedBox(width: 12),
                    Text(
                      item.type.label.toUpperCase(),
                      style: context.text.labelMedium?.copyWith(
                        color: visual.color,
                        fontWeight: FontWeight.w800,
                        letterSpacing: 1,
                      ),
                    ),
                    const Spacer(),
                    if (day != null)
                      Text(
                        'Day $day',
                        style: context.text.titleSmall?.copyWith(
                          color: visual.color,
                        ),
                      ),
                  ],
                ),
                const SizedBox(height: 16),
                Text(item.title, style: context.text.headlineSmall),
              ],
            ),
          ),
          const SizedBox(height: 16),
          AppCard(
            padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
            child: Column(
              children: [
                InfoRow(
                  icon: LucideIcons.calendarDays,
                  label: 'Date',
                  value: Dates.weekdayLong(item.startsAt),
                ),
                InfoRow(
                  icon: LucideIcons.clock,
                  label: 'Time',
                  value: item.endsAt == null
                      ? Dates.time(item.startsAt)
                      : '${Dates.time(item.startsAt)} – ${Dates.time(item.endsAt!)}',
                ),
                InfoRow(
                  icon: LucideIcons.mapPin,
                  label: 'Location',
                  value: item.location,
                  trailing: IconButton(
                    tooltip: 'Open in maps',
                    icon: const Icon(LucideIcons.navigation, size: 18),
                    onPressed: () => showComingSoon(context, 'Map directions'),
                  ),
                ),
                if (item.estimatedCostCents > 0)
                  InfoRow(
                    icon: LucideIcons.wallet,
                    label: 'Estimated cost',
                    value: Money.format(item.estimatedCostCents),
                  ),
              ],
            ),
          ),
          if (item.notes.isNotEmpty) ...[
            const SizedBox(height: 16),
            Text('Notes', style: context.text.titleMedium),
            const SizedBox(height: 8),
            AppCard(
              child: Text(
                item.notes,
                style: context.text.bodyLarge?.copyWith(height: 1.5),
              ),
            ),
          ],
          const SizedBox(height: 16),
          AppCard(
            child: Row(
              children: [
                UserAvatar(user: creator, size: 36),
                const SizedBox(width: 12),
                Expanded(
                  child: Text(
                    'Added by ${creator?.name ?? 'a member'}',
                    style: context.text.bodyMedium,
                  ),
                ),
              ],
            ),
          ),
          if (item.estimatedCostCents > 0 && role != null) ...[
            const SizedBox(height: 20),
            OutlinedButton.icon(
              onPressed: () => context.push(AppRoutes.addExpenseFor(tripId)),
              icon: const Icon(LucideIcons.receipt, size: 18),
              label: const Text('Record the actual cost as an expense'),
            ),
          ],
          if (!canEdit && role != null) ...[
            const SizedBox(height: 16),
            Text(
              'Only the person who added this activity, the owner or an '
              'admin can edit it.',
              textAlign: TextAlign.center,
              style: context.text.bodySmall?.copyWith(
                color: context.palette.muted,
              ),
            ),
          ],
        ],
      ),
    );
  }
}
