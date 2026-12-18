import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:material_ui/material_ui.dart';

import '../../app/not_found_screen.dart';
import '../../app/routes.dart';
import '../../core/theme/app_colors.dart';
import '../../core/widgets/badges.dart';
import '../../core/widgets/common.dart';
import '../../core/widgets/visuals.dart';
import '../../data/models/trip.dart';
import '../../data/repositories/selectors.dart';
import 'widgets/audience_editor.dart';

/// "Who can see this tour": the selected people of a Custom tour, managed
/// by the owner and admins. Members always see their own tours.
class TripAudienceScreen extends ConsumerWidget {
  const TripAudienceScreen({super.key, required this.tripId});
  final String tripId;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final trip = ref.watch(tripByIdProvider(tripId));
    final role = ref.watch(myRoleProvider(tripId));
    if (trip == null || role == null || !role.canEditTrip) {
      return const NotFoundScreen(
        title: 'Not available',
        message: 'Only the tour owner and admins can manage who sees it.',
      );
    }
    final isCustom = trip.visibility == TripVisibility.custom;

    return Scaffold(
      appBar: AppBar(title: const Text('Who can see this tour')),
      body: ListView(
        padding: const EdgeInsets.all(20),
        children: [
          AppCard(
            padding: const EdgeInsets.all(14),
            child: Row(
              children: [
                IconBox(
                  icon: trip.visibility.icon,
                  color: context.colors.primary,
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      TripVisibilityBadge(trip.visibility),
                      const SizedBox(height: 6),
                      Text(
                        trip.visibility.description,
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
          const SizedBox(height: 20),
          if (isCustom)
            AudienceEditor(tripId: trip.id)
          else ...[
            Text(
              'Selected people apply only to Custom tours. Change the '
              'visibility to Custom in the trip settings to choose who can '
              'see it.',
              style: context.text.bodyMedium,
            ),
            const SizedBox(height: 12),
            OutlinedButton.icon(
              onPressed: () => context.push(AppRoutes.editTrip(trip.id)),
              icon: const Icon(LucideIcons.settings2, size: 16),
              label: const Text('Trip settings'),
            ),
          ],
        ],
      ),
    );
  }
}
