import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:material_ui/material_ui.dart';

import '../../app/not_found_screen.dart';
import '../../app/routes.dart';
import '../../core/logic/booking_rules.dart';
import '../../core/logic/budget_calculator.dart';
import '../../core/theme/app_colors.dart';
import '../../core/utils/formatters.dart';
import '../../core/widgets/badges.dart';
import '../../core/widgets/common.dart';
import '../../core/widgets/feedback.dart';
import '../../core/widgets/trip_cover.dart';
import '../../core/widgets/user_avatar.dart';
import '../../core/widgets/visuals.dart';
import '../../data/models/booking.dart';
import '../../data/models/trip.dart';
import '../../data/models/trip_member.dart';
import '../../core/config/app_config.dart';
import '../../data/backend/backend.dart';
import '../auth/auth_return.dart';
import '../../data/repositories/selectors.dart';

/// Public preview of a trip, shown before the user joins it.
class ExploreTripScreen extends ConsumerWidget {
  const ExploreTripScreen({super.key, required this.tripId});
  final String tripId;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final trip = ref.watch(tripByIdProvider(tripId));
    // Private and Custom tours are hidden from people who may not see them
    // (the server enforces this with RLS; this covers demo mode and links).
    if (trip == null || !ref.watch(canViewTripProvider(tripId))) {
      return const NotFoundScreen(title: 'Trip not found');
    }

    final owner = ref.watch(userByIdProvider(trip.ownerId));
    // Guests see only the organiser, never the other members.
    final guest = ref.watch(isGuestProvider);
    final members = guest
        ? const <TripMember>[]
        : ref.watch(activeMembersProvider(trip.id));
    // Non-members cannot see the member list on the server, only the count.
    final memberCount = ref.watch(tripMemberCountProvider(trip.id));
    final itinerary = ref.watch(tripItineraryProvider(trip.id));
    final perPerson = BudgetSummary(
      budgetCents: trip.budgetCents,
      spentCents: 0,
    ).perPerson(memberCount);
    // Places, counted like the database: a confirmed group booking takes
    // one place per participant.
    final spotsLeft = ref.watch(tripPlacesProvider(trip.id)).left;

    return Scaffold(
      body: CustomScrollView(
        slivers: [
          SliverAppBar(
            expandedHeight: 260,
            pinned: true,
            foregroundColor: Colors.white,
            backgroundColor: AppColors
                .coverGradients[trip.coverStyle %
                    AppColors.coverGradients.length]
                .last,
            leading: const _CircleBack(),
            actions: [
              Padding(
                padding: const EdgeInsets.only(right: 8),
                child: _CircleIcon(
                  icon: LucideIcons.share2,
                  tooltip: 'Share trip',
                  onTap: () => showComingSoon(context, 'Sharing trip links'),
                ),
              ),
            ],
            flexibleSpace: FlexibleSpaceBar(
              background: TripCover(
                trip: trip,
                height: 300,
                child: Padding(
                  padding: const EdgeInsets.fromLTRB(20, 0, 20, 20),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    mainAxisAlignment: MainAxisAlignment.end,
                    children: [
                      Wrap(
                        spacing: 8,
                        runSpacing: 6,
                        children: [
                          TripStatusBadge(trip.status, onImage: true),
                          TripVisibilityBadge(trip.visibility, onImage: true),
                          StatusPill(
                            label: trip.category.label,
                            icon: trip.category.icon,
                            color: Colors.white,
                            background: Colors.white.withValues(alpha: 0.22),
                          ),
                        ],
                      ),
                      const SizedBox(height: 10),
                      Text(
                        trip.title,
                        style: context.text.headlineSmall?.copyWith(
                          color: Colors.white,
                        ),
                      ),
                      const SizedBox(height: 4),
                      Row(
                        children: [
                          const Icon(
                            LucideIcons.mapPin,
                            size: 15,
                            color: Colors.white70,
                          ),
                          const SizedBox(width: 4),
                          Expanded(
                            child: Text(
                              trip.destination,
                              style: context.text.bodyMedium?.copyWith(
                                color: Colors.white70,
                              ),
                            ),
                          ),
                        ],
                      ),
                    ],
                  ),
                ),
              ),
            ),
          ),
          SliverPadding(
            padding: const EdgeInsets.fromLTRB(20, 20, 20, 24),
            sliver: SliverList.list(
              children: [
                Row(
                  children: [
                    Expanded(
                      child: StatTile(
                        label: 'Dates',
                        value: '${trip.durationDays} days',
                        caption: Dates.range(trip.startDate, trip.endDate),
                        icon: LucideIcons.calendarDays,
                      ),
                    ),
                    const SizedBox(width: 10),
                    Expanded(
                      child: StatTile(
                        label: 'Est. per person',
                        value: Money.format(perPerson),
                        caption: 'Total ${Money.format(trip.budgetCents)}',
                        icon: LucideIcons.wallet,
                        color: AppColors.accent,
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 20),
                Text('About this trip', style: context.text.titleMedium),
                const SizedBox(height: 8),
                Text(
                  trip.description,
                  style: context.text.bodyLarge?.copyWith(height: 1.55),
                ),
                const SizedBox(height: 20),
                Text('Organiser', style: context.text.titleMedium),
                const SizedBox(height: 10),
                AppCard(
                  child: Row(
                    children: [
                      UserAvatar(user: owner, size: 48),
                      const SizedBox(width: 12),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              owner?.name ?? 'Unknown',
                              style: context.text.titleSmall,
                            ),
                            const SizedBox(height: 2),
                            Text(
                              owner?.bio.isNotEmpty == true
                                  ? owner!.bio
                                  : 'Trip organiser',
                              maxLines: 2,
                              overflow: TextOverflow.ellipsis,
                              style: context.text.bodySmall?.copyWith(
                                color: context.palette.muted,
                              ),
                            ),
                          ],
                        ),
                      ),
                      const RoleBadge(TripRole.owner),
                    ],
                  ),
                ),
                const SizedBox(height: 20),
                Row(
                  children: [
                    Expanded(
                      child: Text(
                        'Who is going ($memberCount)',
                        style: context.text.titleMedium,
                      ),
                    ),
                    Text(
                      spotsLeft > 0
                          ? '$spotsLeft spot${spotsLeft == 1 ? '' : 's'} left'
                          : 'Full',
                      style: context.text.labelLarge?.copyWith(
                        color: spotsLeft > 0
                            ? context.palette.positive
                            : context.palette.negative,
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 10),
                Wrap(
                  spacing: 14,
                  runSpacing: 12,
                  children: [
                    for (final m in members)
                      _MemberChip(userId: m.userId, role: m.role),
                    if (members.isEmpty)
                      _MemberChip(userId: trip.ownerId, role: TripRole.owner),
                  ],
                ),
                const SizedBox(height: 20),
                Text('Itinerary preview', style: context.text.titleMedium),
                const SizedBox(height: 10),
                if (itinerary.isEmpty)
                  AppCard(
                    child: Row(
                      children: [
                        Icon(
                          LucideIcons.calendarRange,
                          color: context.palette.muted,
                        ),
                        const SizedBox(width: 12),
                        Expanded(
                          child: Text(
                            'The organiser has not shared an itinerary yet.',
                            style: context.text.bodyMedium?.copyWith(
                              color: context.palette.muted,
                            ),
                          ),
                        ),
                      ],
                    ),
                  )
                else
                  AppCard(
                    padding: const EdgeInsets.symmetric(vertical: 6),
                    child: Column(
                      children: [
                        for (final item in itinerary.take(4))
                          ListTile(
                            leading: IconBox(
                              icon: item.type.visual.icon,
                              color: item.type.visual.color,
                              size: 38,
                            ),
                            title: Text(
                              item.title,
                              style: context.text.titleSmall,
                            ),
                            subtitle: Text(
                              'Day ${trip.dayNumberOf(item.startsAt) ?? '-'} · ${Dates.time(item.startsAt)}',
                              style: context.text.bodySmall,
                            ),
                          ),
                        if (itinerary.length > 4)
                          Padding(
                            padding: const EdgeInsets.only(bottom: 8),
                            child: Text(
                              '+ ${itinerary.length - 4} more after you join',
                              style: context.text.labelMedium?.copyWith(
                                color: context.palette.muted,
                              ),
                            ),
                          ),
                      ],
                    ),
                  ),
              ],
            ),
          ),
        ],
      ),
      bottomNavigationBar: _JoinBar(trip: trip, full: spotsLeft <= 0),
    );
  }
}

class _MemberChip extends ConsumerWidget {
  const _MemberChip({required this.userId, required this.role});
  final String userId;
  final TripRole role;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final user = ref.watch(userByIdProvider(userId));
    return SizedBox(
      width: 64,
      child: Column(
        children: [
          UserAvatar(user: user, size: 48),
          const SizedBox(height: 4),
          Text(
            firstNameOf(user?.name ?? '?'),
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: context.text.labelSmall,
          ),
          if (role != TripRole.member)
            Text(
              role.label,
              style: context.text.labelSmall?.copyWith(
                color: context.palette.muted,
                fontSize: 10,
              ),
            ),
        ],
      ),
    );
  }
}

/// Bottom action bar: request / cancel / respond / open, depending on status.
class _JoinBar extends ConsumerStatefulWidget {
  const _JoinBar({required this.trip, required this.full});
  final Trip trip;
  final bool full;

  @override
  ConsumerState<_JoinBar> createState() => _JoinBarState();
}

class _JoinBarState extends ConsumerState<_JoinBar> {
  bool _busy = false;

  Future<void> _request() async {
    if (!requireSignIn(
      context,
      reason: 'Please log in or create an account to join this tour.',
    )) {
      return;
    }
    final message = await showModalBottomSheet<String>(
      context: context,
      isScrollControlled: true,
      builder: (_) => const _JoinRequestSheet(),
    );
    if (message == null || !mounted || _busy) return;
    setState(() => _busy = true);
    final backend = ref.read(backendProvider);
    try {
      await backend.requestToJoin(widget.trip.id, message);
      if (!mounted) return;
      showSuccess(
        context,
        backend.mode == DataMode.mock
            ? 'Join request saved (demo). The organiser can approve it.'
            : 'Join request sent. The organiser can approve it.',
      );
    } on BackendFailure catch (e) {
      if (mounted) showError(context, e.message);
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _cancel(TripMember m) async {
    final ok = await showConfirmDialog(
      context,
      title: 'Cancel join request?',
      message: 'You can send a new request later.',
      confirmLabel: 'Cancel request',
      cancelLabel: 'Keep',
      destructive: true,
    );
    if (!ok || !mounted || _busy) return;
    setState(() => _busy = true);
    try {
      await ref.read(backendProvider).cancelJoinRequest(m);
      if (mounted) showInfo(context, 'Join request cancelled');
    } on BackendFailure catch (e) {
      if (mounted) showError(context, e.message);
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _respond(TripMember m, bool accept) async {
    if (_busy) return;
    setState(() => _busy = true);
    try {
      await ref.read(backendProvider).respondToInvitation(m, accept: accept);
    } on BackendFailure catch (e) {
      if (!mounted) return;
      setState(() => _busy = false);
      showError(context, e.message);
      return;
    }
    if (!mounted) return;
    setState(() => _busy = false);
    if (accept) {
      showSuccess(context, 'You joined ${widget.trip.title}');
      context.pushReplacement(AppRoutes.trip(widget.trip.id));
    } else {
      showInfo(context, 'Invitation declined');
    }
  }

  /// Not a member: book the tour and, for Public tours, ask to join it.
  Widget _bookOrJoin(TripMember? mine) {
    final trip = widget.trip;
    final booking = ref.watch(myOpenBookingProvider(trip.id));
    if (booking != null) return _BookingStatusRow(booking: booking);

    final eligibility = bookingEligibility(
      trip: trip,
      userId: ref.watch(currentUserIdProvider),
      isActiveMember: false,
      openBooking: null,
    );
    final canBook = eligibility == BookingEligibility.allowed;
    final canJoin = trip.visibility == TripVisibility.public && !widget.full;

    // Guests are sent to sign in first (router guard), then come back to
    // this tour's booking form.
    final Widget book = FilledButton.icon(
      key: const Key('book-tour-button'),
      onPressed: canBook
          ? () => context.push(AppRoutes.bookTour(trip.id))
          : null,
      icon: const Icon(LucideIcons.ticket, size: 18),
      label: Text(
        canBook ? 'Book tour' : eligibility.message,
        overflow: TextOverflow.ellipsis,
      ),
    );
    if (!canJoin) return book;
    return Row(
      children: [
        Expanded(
          child: OutlinedButton(
            key: const Key('request-join-button'),
            onPressed: _busy ? null : _request,
            child: Text(
              mine?.status == MembershipStatus.declined
                  ? 'Request again'
                  : 'Request to join',
              overflow: TextOverflow.ellipsis,
            ),
          ),
        ),
        const SizedBox(width: 12),
        Expanded(child: book),
      ],
    );
  }

  @override
  Widget build(BuildContext context) {
    final mine = ref.watch(myMembershipProvider(widget.trip.id));
    final Widget content = switch (mine?.status) {
      MembershipStatus.active => FilledButton.icon(
        onPressed: () => context.push(AppRoutes.trip(widget.trip.id)),
        icon: const Icon(LucideIcons.arrowRight, size: 18),
        label: const Text('Open trip workspace'),
      ),
      MembershipStatus.requested => Row(
        children: [
          Expanded(
            child: Row(
              children: [
                Icon(LucideIcons.clock, color: context.palette.warning),
                const SizedBox(width: 8),
                Expanded(
                  child: Text(
                    'Request sent. Waiting for the organiser.',
                    style: context.text.bodyMedium,
                  ),
                ),
              ],
            ),
          ),
          TextButton(
            onPressed: () => _cancel(mine!),
            child: const Text('Cancel'),
          ),
        ],
      ),
      MembershipStatus.invited => Row(
        children: [
          Expanded(
            child: OutlinedButton(
              onPressed: _busy ? null : () => _respond(mine!, false),
              child: const Text('Decline'),
            ),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: LoadingButton(
              label: 'Accept invite',
              loading: _busy,
              onPressed: () => _respond(mine!, true),
            ),
          ),
        ],
      ),
      _ => _bookOrJoin(mine),
    };

    return SafeArea(
      child: Container(
        padding: const EdgeInsets.fromLTRB(20, 12, 20, 12),
        decoration: BoxDecoration(
          color: context.colors.surface,
          border: Border(top: BorderSide(color: context.colors.outlineVariant)),
        ),
        child: SizedBox(
          width: double.infinity,
          child: ref.watch(isGuestProvider)
              ? Column(
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    Padding(
                      padding: const EdgeInsets.only(bottom: 8),
                      child: Text(
                        'Browsing as a guest. You will be asked to log in '
                        'or sign up to book or join.',
                        key: const Key('guest-booking-hint'),
                        textAlign: TextAlign.center,
                        style: context.text.bodySmall?.copyWith(
                          color: context.palette.muted,
                        ),
                      ),
                    ),
                    content,
                  ],
                )
              : content,
        ),
      ),
    );
  }
}

/// The user's open booking for this tour, in the bottom bar.
class _BookingStatusRow extends StatelessWidget {
  const _BookingStatusRow({required this.booking});
  final TourBooking booking;

  @override
  Widget build(BuildContext context) {
    return Row(
      key: const Key('my-booking-status'),
      children: [
        BookingStatusBadge(booking.status),
        const SizedBox(width: 10),
        Expanded(
          child: Text(
            booking.status == BookingStatus.pending
                ? 'Booking sent. Waiting for the organiser.'
                : 'Your booking is confirmed.',
            style: context.text.bodyMedium,
          ),
        ),
        TextButton(
          onPressed: () => context.push(AppRoutes.myBookings),
          child: const Text('My bookings'),
        ),
      ],
    );
  }
}

class _JoinRequestSheet extends StatefulWidget {
  const _JoinRequestSheet();

  @override
  State<_JoinRequestSheet> createState() => _JoinRequestSheetState();
}

class _JoinRequestSheetState extends State<_JoinRequestSheet> {
  final _message = TextEditingController();

  @override
  void dispose() {
    _message.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: EdgeInsets.fromLTRB(
        20,
        0,
        20,
        MediaQuery.viewInsetsOf(context).bottom + 20,
      ),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text('Request to join', style: context.text.titleLarge),
          const SizedBox(height: 6),
          Text(
            'Introduce yourself to the organiser (optional).',
            style: context.text.bodyMedium?.copyWith(
              color: context.palette.muted,
            ),
          ),
          const SizedBox(height: 16),
          TextField(
            controller: _message,
            maxLines: 3,
            maxLength: 200,
            autofocus: true,
            decoration: const InputDecoration(
              hintText: "Hi! I'd love to join. I can help with...",
            ),
          ),
          const SizedBox(height: 8),
          SizedBox(
            width: double.infinity,
            child: FilledButton(
              onPressed: () => Navigator.pop(context, _message.text.trim()),
              child: const Text('Send request'),
            ),
          ),
        ],
      ),
    );
  }
}

class _CircleBack extends StatelessWidget {
  const _CircleBack();

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.all(8),
      child: _CircleIcon(
        icon: LucideIcons.arrowLeft,
        tooltip: 'Back',
        onTap: () =>
            context.canPop() ? context.pop() : context.go(AppRoutes.explore),
      ),
    );
  }
}

class _CircleIcon extends StatelessWidget {
  const _CircleIcon({
    required this.icon,
    required this.tooltip,
    required this.onTap,
  });

  final IconData icon;
  final String tooltip;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return Material(
      color: Colors.black.withValues(alpha: 0.3),
      shape: const CircleBorder(),
      child: IconButton(
        tooltip: tooltip,
        icon: Icon(icon, color: Colors.white, size: 20),
        onPressed: onTap,
      ),
    );
  }
}
