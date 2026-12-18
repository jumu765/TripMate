// Connects Explore Bangladesh to the existing trip and itinerary modules:
// adding attractions to a trip's itinerary and sharing a destination with
// trip members. Uses the existing backend and selectors unchanged.

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:material_ui/material_ui.dart';

import '../../auth/auth_return.dart';
import '../../../app/routes.dart';
import '../../../core/theme/app_colors.dart';
import '../../../core/utils/formatters.dart';
import '../../../core/widgets/feedback.dart';
import '../../../data/backend/backend.dart';
import '../../../data/models/itinerary_item.dart';
import '../../../data/models/trip.dart';
import '../../../data/repositories/selectors.dart';
import '../data/explore_models.dart';
import '../data/explore_providers.dart';
import '../logic/explore_logic.dart';

/// Trips whose itinerary the user may add to (same rule as the server's
/// `can_add_itinerary`: owner/admin, or a member when the trip allows it).
List<Trip> itineraryTripsOf(WidgetRef ref) => [
  for (final t in ref.watch(myTripsProvider))
    if (!t.isArchived && !t.isCancelled)
      if (ref.watch(myRoleProvider(t.id)) case final role?)
        if (role.canEditTrip || t.memberCanAddItinerary) t,
];

/// Open trips the user is an active member of (may share to).
List<Trip> shareableTripsOf(WidgetRef ref) => [
  for (final t in ref.watch(myTripsProvider))
    if (!t.isArchived &&
        !t.isCancelled &&
        ref.watch(myRoleProvider(t.id)) != null)
      t,
];

/// New-trip form pre-filled for [d] (and optionally a budget).
String planTripRoute(ExploreDestination d) => AppRoutes.createTripFor(
  destination: d.tripDestination,
  category: TripCategory.values.byName(
    tripCategoryNameFor(d.primaryCategoryId),
  ),
);

/// Adding to an itinerary and sharing need an account: guests are asked to
/// sign in first and come back to this page.
Future<void> showAddToItinerarySheet(
  BuildContext context,
  ExploreDestination destination, {
  Set<String> preselected = const {},
}) async {
  if (!requireSignIn(
    context,
    reason: 'Please log in or create an account to add places to a trip.',
  )) {
    return;
  }
  await showModalBottomSheet<void>(
    context: context,
    isScrollControlled: true,
    showDragHandle: true,
    useSafeArea: true,
    builder: (_) =>
        AddToItinerarySheet(destination: destination, preselected: preselected),
  );
}

Future<void> showShareWithTripSheet(
  BuildContext context,
  ExploreDestination destination,
) async {
  if (!requireSignIn(
    context,
    reason: 'Please log in or create an account to share with a trip.',
  )) {
    return;
  }
  await showModalBottomSheet<void>(
    context: context,
    isScrollControlled: true,
    showDragHandle: true,
    useSafeArea: true,
    builder: (_) => ShareWithTripSheet(destination: destination),
  );
}

// ------------------------------------------------------- add to itinerary --

class AddToItinerarySheet extends ConsumerStatefulWidget {
  const AddToItinerarySheet({
    super.key,
    required this.destination,
    this.preselected = const {},
  });

  final ExploreDestination destination;

  /// Attraction ids ticked when the sheet opens.
  final Set<String> preselected;

  static const destinationStop = '__destination__';

  @override
  ConsumerState<AddToItinerarySheet> createState() =>
      _AddToItinerarySheetState();
}

class _AddToItinerarySheetState extends ConsumerState<AddToItinerarySheet> {
  late final Set<String> _stops = widget.preselected.isNotEmpty
      ? {...widget.preselected}
      : widget.destination.attractions.isEmpty
      ? {AddToItinerarySheet.destinationStop}
      : <String>{};
  String? _tripId;
  DateTime? _date;
  TimeOfDay _time = const TimeOfDay(hour: 9, minute: 0);

  DateTime _clampDate(DateTime d, Trip t) {
    final day = DateUtils.dateOnly(d);
    final start = DateUtils.dateOnly(t.startDate);
    final end = DateUtils.dateOnly(t.endDate);
    if (day.isBefore(start)) return start;
    if (day.isAfter(end)) return end;
    return day;
  }

  @override
  Widget build(BuildContext context) {
    final d = widget.destination;
    final trips = itineraryTripsOf(ref);
    final trip =
        trips.where((t) => t.id == _tripId).firstOrNull ?? trips.firstOrNull;
    final date = trip == null
        ? null
        : (_date ?? _clampDate(DateTime.now(), trip));

    return Padding(
      padding: EdgeInsets.only(
        left: 20,
        right: 20,
        bottom: MediaQuery.viewInsetsOf(context).bottom + 20,
      ),
      child: SingleChildScrollView(
        child: Column(
          key: const Key('explore-itinerary-sheet'),
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Text("Add to a trip's itinerary", style: context.text.titleLarge),
            const SizedBox(height: 4),
            Text(
              'Stops are added as sightseeing activities. Times are a '
              'starting point: adjust them in the itinerary.',
              style: context.text.bodySmall?.copyWith(
                color: context.palette.muted,
              ),
            ),
            const SizedBox(height: 16),
            if (trips.isEmpty) ...[
              Text(
                'You have no open trip whose itinerary you can edit.',
                key: const Key('explore-itinerary-no-trips'),
                style: context.text.bodyMedium,
              ),
              const SizedBox(height: 12),
              FilledButton.icon(
                onPressed: () {
                  Navigator.pop(context);
                  context.push(planTripRoute(d));
                },
                icon: const Icon(LucideIcons.plus),
                label: Text('Plan a trip to ${d.name}'),
              ),
            ] else ...[
              DropdownButtonFormField<String>(
                key: const Key('explore-itinerary-trip'),
                initialValue: trip!.id,
                isExpanded: true,
                decoration: const InputDecoration(labelText: 'Trip'),
                items: [
                  for (final t in trips)
                    DropdownMenuItem(
                      value: t.id,
                      child: Text(
                        '${t.title} · ${Dates.range(t.startDate, t.endDate)}',
                        overflow: TextOverflow.ellipsis,
                      ),
                    ),
                ],
                onChanged: (id) => setState(() {
                  _tripId = id;
                  _date = null;
                }),
              ),
              const SizedBox(height: 12),
              Row(
                children: [
                  Expanded(
                    child: OutlinedButton.icon(
                      key: const Key('explore-itinerary-date'),
                      onPressed: () async {
                        final picked = await showDatePicker(
                          context: context,
                          initialDate: date,
                          firstDate: DateUtils.dateOnly(trip.startDate),
                          lastDate: DateUtils.dateOnly(trip.endDate),
                        );
                        if (picked != null) setState(() => _date = picked);
                      },
                      icon: const Icon(LucideIcons.calendar, size: 18),
                      label: Text(Dates.day(date!)),
                    ),
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: OutlinedButton.icon(
                      key: const Key('explore-itinerary-time'),
                      onPressed: () async {
                        final picked = await showTimePicker(
                          context: context,
                          initialTime: _time,
                        );
                        if (picked != null) setState(() => _time = picked);
                      },
                      icon: const Icon(LucideIcons.clock, size: 18),
                      label: Text(_time.format(context)),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 12),
              Text('Stops', style: context.text.titleSmall),
              CheckboxListTile(
                key: const Key('explore-stop-destination'),
                contentPadding: EdgeInsets.zero,
                value: _stops.contains(AddToItinerarySheet.destinationStop),
                title: Text(d.name),
                subtitle: Text(d.locationLabel),
                onChanged: (v) => setState(
                  () => v!
                      ? _stops.add(AddToItinerarySheet.destinationStop)
                      : _stops.remove(AddToItinerarySheet.destinationStop),
                ),
              ),
              for (final a in d.attractions)
                CheckboxListTile(
                  key: Key('explore-stop-${a.id}'),
                  contentPadding: EdgeInsets.zero,
                  value: _stops.contains(a.id),
                  title: Text(a.name),
                  onChanged: (v) => setState(
                    () => v! ? _stops.add(a.id) : _stops.remove(a.id),
                  ),
                ),
              const SizedBox(height: 12),
              FilledButton.icon(
                key: const Key('explore-itinerary-add'),
                onPressed: _stops.isEmpty
                    ? null
                    : () => _add(trip, date, context),
                icon: const Icon(LucideIcons.calendarPlus),
                label: Text(
                  _stops.length == 1
                      ? 'Add 1 stop'
                      : 'Add ${_stops.length} stops',
                ),
              ),
            ],
          ],
        ),
      ),
    );
  }

  Future<void> _add(Trip trip, DateTime date, BuildContext context) async {
    final d = widget.destination;
    final backend = ref.read(backendProvider);
    final stops = [
      if (_stops.contains(AddToItinerarySheet.destinationStop))
        (d.name, d.locationLabel),
      for (final a in d.attractions)
        if (_stops.contains(a.id)) (a.name, '${a.name}, ${d.district}'),
    ];
    final start = DateTime(
      date.year,
      date.month,
      date.day,
      _time.hour,
      _time.minute,
    );
    final navigator = Navigator.of(context);
    final ok = await runWithProgress(
      context,
      () async {
        for (var i = 0; i < stops.length; i++) {
          await backend.addActivity(
            tripId: trip.id,
            title: stops[i].$1,
            location: stops[i].$2,
            startsAt: start.add(Duration(hours: i)),
            type: ActivityType.sightseeing,
            notes:
                'Added from the Explore Bangladesh guide to ${d.name}. '
                'Check opening times and access locally.',
          );
        }
      },
      label: 'Adding to ${trip.title}…',
      success: savedMessage(
        backend,
        stops.length == 1
            ? 'Added to ${trip.title}'
            : 'Added ${stops.length} stops to ${trip.title}',
      ),
    );
    if (ok) navigator.pop();
  }
}

// ---------------------------------------------------------------- share --

class ShareWithTripSheet extends ConsumerStatefulWidget {
  const ShareWithTripSheet({super.key, required this.destination});
  final ExploreDestination destination;

  @override
  ConsumerState<ShareWithTripSheet> createState() => _ShareWithTripSheetState();
}

class _ShareWithTripSheetState extends ConsumerState<ShareWithTripSheet> {
  String? _tripId;
  final _note = TextEditingController();

  @override
  void dispose() {
    _note.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final d = widget.destination;
    final trips = shareableTripsOf(ref);
    final trip =
        trips.where((t) => t.id == _tripId).firstOrNull ?? trips.firstOrNull;
    return Padding(
      padding: EdgeInsets.only(
        left: 20,
        right: 20,
        bottom: MediaQuery.viewInsetsOf(context).bottom + 20,
      ),
      child: SingleChildScrollView(
        child: Column(
          key: const Key('explore-share-sheet'),
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Text('Share with trip members', style: context.text.titleLarge),
            const SizedBox(height: 4),
            Text(
              'Members of the trip get a notification about the ${d.name} '
              'guide.',
              style: context.text.bodySmall?.copyWith(
                color: context.palette.muted,
              ),
            ),
            const SizedBox(height: 16),
            if (trips.isEmpty)
              Text(
                'Join or create a trip to share destinations with its members.',
                key: const Key('explore-share-no-trips'),
                style: context.text.bodyMedium,
              )
            else ...[
              DropdownButtonFormField<String>(
                key: const Key('explore-share-trip'),
                initialValue: trip!.id,
                isExpanded: true,
                decoration: const InputDecoration(labelText: 'Trip'),
                items: [
                  for (final t in trips)
                    DropdownMenuItem(
                      value: t.id,
                      child: Text(t.title, overflow: TextOverflow.ellipsis),
                    ),
                ],
                onChanged: (id) => setState(() => _tripId = id),
              ),
              const SizedBox(height: 12),
              TextField(
                key: const Key('explore-share-note'),
                controller: _note,
                maxLength: 300,
                maxLines: 2,
                decoration: const InputDecoration(
                  labelText: 'Note (optional)',
                  hintText: 'e.g. Worth a day trip?',
                ),
              ),
              const SizedBox(height: 8),
              FilledButton.icon(
                key: const Key('explore-share-send'),
                onPressed: () => _share(trip, context),
                icon: const Icon(LucideIcons.send),
                label: const Text('Share'),
              ),
            ],
          ],
        ),
      ),
    );
  }

  Future<void> _share(Trip trip, BuildContext context) async {
    final repo = ref.read(exploreRepositoryProvider);
    final navigator = Navigator.of(context);
    final ok = await runWithProgress(
      context,
      () => repo.shareWithTrip(
        tripId: trip.id,
        destinationId: widget.destination.id,
        note: _note.text,
      ),
      label: 'Sharing…',
      success: repo.isDemo
          ? 'Shared with ${trip.title} on this device'
          : 'Shared with the members of ${trip.title}',
    );
    if (ok) {
      ref.invalidate(exploreSharesProvider(widget.destination.id));
      navigator.pop();
    }
  }
}

/// A small coloured tag used for a trip in "Shared in your trips".
class ExploreShareChip extends ConsumerWidget {
  const ExploreShareChip({super.key, required this.share});
  final ExploreShare share;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final trip = ref.watch(tripByIdProvider(share.tripId));
    final by = ref.watch(userByIdProvider(share.sharedBy));
    return ListTile(
      contentPadding: EdgeInsets.zero,
      leading: const Icon(LucideIcons.users, color: AppColors.accent),
      title: Text(trip?.title ?? 'A trip'),
      subtitle: Text(
        [
          'Shared by ${by?.name ?? 'a member'} · ${Dates.relative(share.createdAt)}',
          if (share.note.isNotEmpty) '“${share.note}”',
        ].join('\n'),
      ),
      onTap: trip == null ? null : () => context.push(AppRoutes.trip(trip.id)),
    );
  }
}
