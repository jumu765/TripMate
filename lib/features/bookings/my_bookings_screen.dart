import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:material_ui/material_ui.dart';

import '../../app/routes.dart';
import '../../core/utils/formatters.dart';
import '../../core/widgets/feedback.dart';
import '../../core/widgets/states.dart';
import '../../data/backend/backend.dart';
import '../../data/models/booking.dart';
import '../../data/repositories/selectors.dart';
import 'widgets/booking_card.dart';

/// The current user's booking history and status.
class MyBookingsScreen extends ConsumerWidget {
  const MyBookingsScreen({super.key});

  Future<void> _cancel(
    BuildContext context,
    WidgetRef ref,
    TourBooking b,
  ) async {
    final ok = await showConfirmDialog(
      context,
      title: 'Cancel this booking?',
      message:
          'The organiser will be told. You can send a new request later '
          'while the tour is open.',
      confirmLabel: 'Cancel booking',
      cancelLabel: 'Keep it',
      destructive: true,
    );
    if (!ok || !context.mounted) return;
    await runWithProgress(
      context,
      () => ref.read(backendProvider).cancelBooking(b),
      label: 'Cancelling…',
      success: 'Booking cancelled',
    );
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final bookings = ref.watch(myBookingsProvider);
    return Scaffold(
      appBar: AppBar(title: const Text('My bookings')),
      body: bookings.isEmpty
          ? EmptyState(
              key: const Key('my-bookings-empty'),
              icon: LucideIcons.ticket,
              title: 'No bookings yet',
              message:
                  'Find a public tour in Explore and tap Book tour to send a '
                  'request.',
              actionLabel: 'Explore tours',
              onAction: () => context.go(AppRoutes.explore),
            )
          : ListView.separated(
              key: const Key('my-bookings-list'),
              padding: const EdgeInsets.all(20),
              itemCount: bookings.length,
              separatorBuilder: (_, _) => const SizedBox(height: 12),
              itemBuilder: (context, i) {
                final b = bookings[i];
                final trip = ref.watch(tripByIdProvider(b.tripId));
                return BookingCard(
                  booking: b,
                  title: trip?.title ?? 'Tour no longer available',
                  subtitle: trip == null
                      ? null
                      : '${trip.destination} · '
                            '${Dates.range(trip.startDate, trip.endDate)}',
                  onTap: trip == null
                      ? null
                      : () => context.push(AppRoutes.exploreTrip(trip.id)),
                  actions: [
                    if (b.isOpen)
                      OutlinedButton.icon(
                        key: Key('booking-cancel-${b.id}'),
                        onPressed: () => _cancel(context, ref, b),
                        icon: const Icon(LucideIcons.x, size: 16),
                        label: const Text('Cancel booking'),
                      ),
                  ],
                );
              },
            ),
    );
  }
}
