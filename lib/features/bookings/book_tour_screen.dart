import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:material_ui/material_ui.dart';

import '../../app/not_found_screen.dart';
import '../../app/routes.dart';
import '../../core/config/app_config.dart';
import '../../core/logic/booking_rules.dart';
import '../../core/theme/app_colors.dart';
import '../../core/utils/formatters.dart';
import '../../core/widgets/badges.dart';
import '../../core/widgets/common.dart';
import '../../core/widgets/feedback.dart';
import '../../core/widgets/form_scroll_view.dart';
import '../../core/widgets/states.dart';
import '../../data/backend/backend.dart';
import '../../data/models/booking.dart';
import '../../data/models/trip.dart';
import '../../data/repositories/selectors.dart';

/// "Book Tour" form. The database checks every rule again (book_tour()).
class BookTourScreen extends ConsumerStatefulWidget {
  const BookTourScreen({super.key, required this.tripId});
  final String tripId;

  @override
  ConsumerState<BookTourScreen> createState() => _BookTourScreenState();
}

class _BookTourScreenState extends ConsumerState<BookTourScreen> {
  final _formKey = GlobalKey<FormState>();
  final _name = TextEditingController();
  final _phone = TextEditingController();
  final _email = TextEditingController();
  final _people = TextEditingController(text: '1');
  final _message = TextEditingController();
  DateTime? _date;
  bool _submitted = false;
  bool _sending = false;
  TourBooking? _done;

  /// One token per form: a repeated submit returns the same booking.
  final _clientToken = newClientToken();

  @override
  void initState() {
    super.initState();
    // Prefilled from the profile; the person can change them.
    final me = ref.read(currentUserProvider);
    _name.text = me.name;
    _phone.text = me.phone;
    _email.text = me.email;
  }

  @override
  void dispose() {
    for (final c in [_name, _phone, _email, _people, _message]) {
      c.dispose();
    }
    super.dispose();
  }

  Future<void> _pickDate(Trip trip) async {
    final w = BookingRules.dateWindow(trip);
    if (w == null) return;
    final picked = await showDatePicker(
      context: context,
      firstDate: w.first,
      lastDate: w.last,
      initialDate: _date ?? w.first,
      helpText: 'Preferred travel date',
    );
    if (picked != null) setState(() => _date = picked);
  }

  void _changePeople(int delta) {
    final n = (int.tryParse(_people.text) ?? 1) + delta;
    if (n < 1 || n > BookingRules.maxParticipants) return;
    setState(() => _people.text = '$n');
  }

  Future<void> _submit(Trip trip) async {
    FocusScope.of(context).unfocus();
    setState(() => _submitted = true);
    final dateError = BookingRules.date(_date, trip);
    if (!_formKey.currentState!.validate() || dateError != null) {
      showError(context, 'Please fix the highlighted fields');
      return;
    }
    if (_sending) return; // no accidental double submission
    setState(() => _sending = true);
    try {
      final booking = await ref
          .read(backendProvider)
          .submitBooking(
            BookingRequest(
              tripId: trip.id,
              fullName: _name.text,
              phone: _phone.text,
              email: _email.text,
              participants: int.parse(_people.text.trim()),
              preferredDate: _date!,
              message: _message.text,
              clientToken: _clientToken,
            ),
          );
      if (!mounted) return;
      setState(() {
        _sending = false;
        _done = booking;
      });
    } on BackendFailure catch (e) {
      if (!mounted) return;
      setState(() => _sending = false);
      showError(context, e.message);
    }
  }

  @override
  Widget build(BuildContext context) {
    final trip = ref.watch(tripByIdProvider(widget.tripId));
    if (trip == null || !ref.watch(canViewTripProvider(widget.tripId))) {
      return const NotFoundScreen(title: 'Tour not found');
    }
    final done = _done;
    if (done != null) {
      return _Confirmation(trip: trip, booking: done);
    }

    final eligibility = bookingEligibility(
      trip: trip,
      userId: ref.watch(currentUserIdProvider),
      isActiveMember: ref.watch(myRoleProvider(trip.id)) != null,
      openBooking: ref.watch(myOpenBookingProvider(trip.id)),
    );

    return Scaffold(
      appBar: AppBar(title: const Text('Book tour')),
      body: eligibility != BookingEligibility.allowed
          ? _NotBookable(trip: trip, eligibility: eligibility)
          : Form(
              key: _formKey,
              autovalidateMode: _submitted
                  ? AutovalidateMode.onUserInteraction
                  : AutovalidateMode.disabled,
              child: FormScrollView(
                padding: const EdgeInsets.fromLTRB(20, 8, 20, 32),
                children: [
                  _TourSummary(trip: trip),
                  const SizedBox(height: 20),
                  const FieldLabel('Your details'),
                  TextFormField(
                    key: const Key('booking-name'),
                    controller: _name,
                    textCapitalization: TextCapitalization.words,
                    textInputAction: TextInputAction.next,
                    autofillHints: const [AutofillHints.name],
                    decoration: const InputDecoration(
                      labelText: 'Full name',
                      prefixIcon: Icon(LucideIcons.user, size: 20),
                    ),
                    validator: BookingRules.name,
                  ),
                  const SizedBox(height: 12),
                  TextFormField(
                    key: const Key('booking-phone'),
                    controller: _phone,
                    keyboardType: TextInputType.phone,
                    textInputAction: TextInputAction.next,
                    autofillHints: const [AutofillHints.telephoneNumber],
                    inputFormatters: [
                      FilteringTextInputFormatter.allow(RegExp(r'[0-9+\s()-]')),
                      LengthLimitingTextInputFormatter(20),
                    ],
                    decoration: const InputDecoration(
                      labelText: 'Contact phone number',
                      hintText: '01712345678',
                      helperText:
                          'Shared only with the tour organiser, so they can '
                          'contact you.',
                      prefixIcon: Icon(LucideIcons.phone, size: 20),
                    ),
                    validator: BookingRules.phone,
                  ),
                  const SizedBox(height: 12),
                  TextFormField(
                    key: const Key('booking-email'),
                    controller: _email,
                    keyboardType: TextInputType.emailAddress,
                    textInputAction: TextInputAction.next,
                    autocorrect: false,
                    autofillHints: const [AutofillHints.email],
                    decoration: const InputDecoration(
                      labelText: 'Email address',
                      prefixIcon: Icon(LucideIcons.mail, size: 20),
                    ),
                    validator: BookingRules.email,
                  ),
                  const SizedBox(height: 20),
                  const FieldLabel('Your trip'),
                  Row(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Expanded(
                        child: TextFormField(
                          key: const Key('booking-participants'),
                          controller: _people,
                          keyboardType: TextInputType.number,
                          inputFormatters: [
                            FilteringTextInputFormatter.digitsOnly,
                            LengthLimitingTextInputFormatter(2),
                          ],
                          decoration: const InputDecoration(
                            labelText: 'Number of participants',
                            prefixIcon: Icon(LucideIcons.users, size: 20),
                          ),
                          validator: BookingRules.participants,
                        ),
                      ),
                      const SizedBox(width: 8),
                      Padding(
                        padding: const EdgeInsets.only(top: 4),
                        child: IconButton.outlined(
                          key: const Key('booking-people-minus'),
                          tooltip: 'Fewer people',
                          onPressed: () => _changePeople(-1),
                          icon: const Icon(LucideIcons.minus, size: 18),
                        ),
                      ),
                      const SizedBox(width: 4),
                      Padding(
                        padding: const EdgeInsets.only(top: 4),
                        child: IconButton.outlined(
                          key: const Key('booking-people-plus'),
                          tooltip: 'More people',
                          onPressed: () => _changePeople(1),
                          icon: const Icon(LucideIcons.plus, size: 18),
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 12),
                  PickerField(
                    key: const Key('booking-date'),
                    label: 'Preferred travel date',
                    value: _date == null ? null : Dates.day(_date!),
                    placeholder: 'Choose a date',
                    icon: LucideIcons.calendarDays,
                    errorText: _submitted
                        ? BookingRules.date(_date, trip)
                        : null,
                    onTap: () => _pickDate(trip),
                  ),
                  const SizedBox(height: 12),
                  TextFormField(
                    key: const Key('booking-message'),
                    controller: _message,
                    maxLines: 4,
                    minLines: 2,
                    maxLength: BookingRules.maxMessage,
                    textCapitalization: TextCapitalization.sentences,
                    decoration: const InputDecoration(
                      labelText: 'Message or special request (optional)',
                      hintText:
                          'Questions, dietary needs, accessibility, pickup...',
                      alignLabelWithHint: true,
                    ),
                    validator: BookingRules.message,
                  ),
                  const SizedBox(height: 16),
                  LoadingButton(
                    key: const Key('booking-submit'),
                    label: 'Submit booking',
                    icon: LucideIcons.ticketCheck,
                    loading: _sending,
                    onPressed: () => _submit(trip),
                  ),
                  const SizedBox(height: 10),
                  Text(
                    ref.isDemo
                        ? 'Demo mode: the request is saved only on this '
                              'device. No payment is taken.'
                        : 'This is a booking request, not a payment. The '
                              'organiser confirms or replies, and you are '
                              'notified.',
                    textAlign: TextAlign.center,
                    style: context.text.bodySmall?.copyWith(
                      color: context.palette.muted,
                    ),
                  ),
                ],
              ),
            ),
    );
  }
}

class _TourSummary extends StatelessWidget {
  const _TourSummary({required this.trip});
  final Trip trip;

  @override
  Widget build(BuildContext context) {
    return AppCard(
      padding: const EdgeInsets.all(14),
      child: Row(
        children: [
          IconBox(icon: LucideIcons.ticket, color: context.colors.primary),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(trip.title, style: context.text.titleSmall),
                const SizedBox(height: 2),
                Text(
                  '${trip.destination} · '
                  '${Dates.range(trip.startDate, trip.endDate)}',
                  style: context.text.bodySmall?.copyWith(
                    color: context.palette.muted,
                  ),
                ),
              ],
            ),
          ),
          TripVisibilityBadge(trip.visibility),
        ],
      ),
    );
  }
}

class _NotBookable extends StatelessWidget {
  const _NotBookable({required this.trip, required this.eligibility});
  final Trip trip;
  final BookingEligibility eligibility;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.all(20),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          _TourSummary(trip: trip),
          const SizedBox(height: 24),
          Icon(LucideIcons.info, size: 36, color: context.palette.muted),
          const SizedBox(height: 12),
          Text(
            eligibility.message,
            key: const Key('booking-not-allowed'),
            textAlign: TextAlign.center,
            style: context.text.bodyLarge,
          ),
          const SizedBox(height: 20),
          if (eligibility == BookingEligibility.alreadyBooked)
            OutlinedButton(
              onPressed: () => context.pushReplacement(AppRoutes.myBookings),
              child: const Text('View my bookings'),
            ),
        ],
      ),
    );
  }
}

class _Confirmation extends StatelessWidget {
  const _Confirmation({required this.trip, required this.booking});
  final Trip trip;
  final TourBooking booking;

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('Booking sent')),
      body: ListView(
        key: const Key('booking-confirmation'),
        padding: const EdgeInsets.all(20),
        children: [
          Icon(
            LucideIcons.circleCheck,
            size: 56,
            color: context.palette.positive,
          ),
          const SizedBox(height: 12),
          Text(
            'Booking request sent',
            textAlign: TextAlign.center,
            style: context.text.titleLarge,
          ),
          const SizedBox(height: 6),
          Text(
            'The organiser of ${trip.title} will confirm or reply. You will '
            'get a notification, and you can follow it in My bookings.',
            textAlign: TextAlign.center,
            style: context.text.bodyMedium?.copyWith(
              color: context.palette.muted,
            ),
          ),
          const MockDataBanner(
            key: Key('booking-demo-note'),
            margin: EdgeInsets.only(top: 16),
            message:
                'Demo booking: saved only on this device for the preview. It '
                'is not a real reservation and no organiser receives it.',
          ),
          const SizedBox(height: 20),
          AppCard(
            padding: const EdgeInsets.all(14),
            child: Column(
              children: [
                InfoRow(
                  icon: LucideIcons.ticket,
                  label: 'Status',
                  value: 'Waiting for the organiser',
                  trailing: BookingStatusBadge(booking.status),
                ),
                InfoRow(
                  icon: LucideIcons.calendarDays,
                  label: 'Preferred date',
                  value: Dates.day(booking.preferredDate),
                ),
                InfoRow(
                  icon: LucideIcons.users,
                  label: 'Participants',
                  value: '${booking.participants}',
                ),
                InfoRow(
                  icon: LucideIcons.phone,
                  label: 'Contact phone',
                  value: booking.phone,
                ),
              ],
            ),
          ),
          const SizedBox(height: 20),
          FilledButton(
            key: const Key('booking-view-mine'),
            onPressed: () => context.pushReplacement(AppRoutes.myBookings),
            child: const Text('View my bookings'),
          ),
          const SizedBox(height: 8),
          OutlinedButton(
            onPressed: () => context.canPop()
                ? context.pop()
                : context.go(AppRoutes.exploreTrip(trip.id)),
            child: const Text('Back to the tour'),
          ),
        ],
      ),
    );
  }
}
