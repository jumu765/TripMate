import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:material_ui/material_ui.dart';

import '../../app/not_found_screen.dart';
import '../../core/logic/booking_rules.dart';
import '../../core/theme/app_colors.dart';
import '../../core/widgets/feedback.dart';
import '../../core/widgets/states.dart';
import '../../data/backend/backend.dart';
import '../../data/models/booking.dart';
import '../../data/repositories/selectors.dart';
import 'widgets/booking_card.dart';

/// The tour organiser's list of booking requests: confirm, reject or
/// cancel. Only the owner and admins reach it (and only they can read the
/// bookings: RLS on trip_bookings).
class TripBookingsScreen extends ConsumerWidget {
  const TripBookingsScreen({super.key, required this.tripId});
  final String tripId;

  Future<void> _review(
    BuildContext context,
    WidgetRef ref,
    TourBooking b,
    BookingStatus to,
  ) async {
    final note = await _askNote(context, b, to);
    if (note == null || !context.mounted) return;
    await runWithProgress(
      context,
      () => ref.read(backendProvider).reviewBooking(b, to, note: note),
      label: 'Saving…',
      success: switch (to) {
        BookingStatus.confirmed => 'Booking confirmed',
        BookingStatus.rejected => 'Booking rejected',
        _ => 'Booking cancelled',
      },
    );
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final trip = ref.watch(tripByIdProvider(tripId));
    final role = ref.watch(myRoleProvider(tripId));
    if (trip == null || role == null || !role.canManageMembers) {
      return const NotFoundScreen(
        title: 'Bookings unavailable',
        message: 'Only the tour organiser and admins can see its bookings.',
      );
    }
    final bookings = ref.watch(tripBookingsProvider(tripId));
    final pending = bookings
        .where((b) => b.status == BookingStatus.pending)
        .length;

    return Scaffold(
      appBar: AppBar(
        title: const Text('Booking requests'),
        bottom: PreferredSize(
          preferredSize: const Size.fromHeight(22),
          child: Padding(
            padding: const EdgeInsets.only(bottom: 8),
            child: Text(
              '${trip.title} · $pending pending',
              style: context.text.bodySmall?.copyWith(
                color: context.palette.muted,
              ),
            ),
          ),
        ),
      ),
      body: bookings.isEmpty
          ? const EmptyState(
              key: Key('trip-bookings-empty'),
              icon: LucideIcons.ticket,
              title: 'No booking requests yet',
              message:
                  'When someone books this tour, their request and contact '
                  'details appear here.',
            )
          : ListView.separated(
              key: const Key('trip-bookings-list'),
              padding: const EdgeInsets.all(20),
              itemCount: bookings.length + 1,
              separatorBuilder: (_, _) => const SizedBox(height: 12),
              itemBuilder: (context, i) {
                if (i == 0) {
                  return Text(
                    'Contact details are shown only to you and the tour '
                    'admins. Use them only to arrange this tour.',
                    style: context.text.bodySmall?.copyWith(
                      color: context.palette.muted,
                    ),
                  );
                }
                final b = bookings[i - 1];
                return BookingCard(
                  booking: b,
                  title: b.fullName,
                  showContact: true,
                  actions: [
                    if (b.status == BookingStatus.pending) ...[
                      OutlinedButton(
                        key: Key('booking-reject-${b.id}'),
                        onPressed: () =>
                            _review(context, ref, b, BookingStatus.rejected),
                        child: const Text('Reject'),
                      ),
                      FilledButton(
                        key: Key('booking-confirm-${b.id}'),
                        onPressed: () =>
                            _review(context, ref, b, BookingStatus.confirmed),
                        child: const Text('Confirm'),
                      ),
                    ],
                    if (b.status == BookingStatus.confirmed)
                      OutlinedButton(
                        key: Key('booking-org-cancel-${b.id}'),
                        onPressed: () =>
                            _review(context, ref, b, BookingStatus.cancelled),
                        child: const Text('Cancel booking'),
                      ),
                  ],
                );
              },
            ),
    );
  }
}

/// Asks for an optional note to the person who booked. Null = cancelled.
Future<String?> _askNote(
  BuildContext context,
  TourBooking b,
  BookingStatus to,
) {
  final controller = TextEditingController();
  final (title, action) = switch (to) {
    BookingStatus.confirmed => ('Confirm ${b.fullName}’s booking?', 'Confirm'),
    BookingStatus.rejected => ('Reject ${b.fullName}’s booking?', 'Reject'),
    _ => ('Cancel ${b.fullName}’s booking?', 'Cancel booking'),
  };
  return showDialog<String>(
    context: context,
    builder: (context) => AlertDialog(
      title: Text(title),
      content: TextField(
        key: const Key('booking-note'),
        controller: controller,
        maxLength: BookingRules.maxNote,
        maxLines: 3,
        minLines: 1,
        textCapitalization: TextCapitalization.sentences,
        decoration: const InputDecoration(
          labelText: 'Note to the traveller (optional)',
          hintText: 'Meeting point, what to bring, or a reason',
        ),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.pop(context),
          child: const Text('Back'),
        ),
        FilledButton(
          key: const Key('booking-note-submit'),
          style: to == BookingStatus.confirmed
              ? null
              : FilledButton.styleFrom(
                  backgroundColor: context.palette.negative,
                ),
          onPressed: () => Navigator.pop(context, controller.text.trim()),
          child: Text(action),
        ),
      ],
    ),
  );
}
