import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:material_ui/material_ui.dart';

import '../../app/routes.dart';
import '../../core/theme/app_colors.dart';
import '../../core/widgets/common.dart';
import '../../core/widgets/states.dart';
import '../../data/models/trip.dart';
import '../../data/backend/backend.dart';
import '../../data/repositories/selectors.dart';
import 'widgets/trip_card.dart';

enum _TripTab {
  upcoming('Upcoming', LucideIcons.calendarClock),
  ongoing('Ongoing', LucideIcons.navigation),
  completed('Completed', LucideIcons.circleCheck),
  cancelled('Cancelled', LucideIcons.circleX),
  archived('Archived', LucideIcons.archive);

  const _TripTab(this.label, this.icon);
  final String label;
  final IconData icon;

  bool matches(Trip t) => switch (this) {
    _TripTab.archived => t.isArchived,
    _TripTab.upcoming => !t.isArchived && t.status == TripStatus.upcoming,
    _TripTab.ongoing => !t.isArchived && t.status == TripStatus.ongoing,
    _TripTab.completed => !t.isArchived && t.status == TripStatus.completed,
    _TripTab.cancelled => !t.isArchived && t.status == TripStatus.cancelled,
  };
}

enum _Sort { date, name, budget }

class MyTripsScreen extends ConsumerStatefulWidget {
  const MyTripsScreen({super.key});

  @override
  ConsumerState<MyTripsScreen> createState() => _MyTripsScreenState();
}

class _MyTripsScreenState extends ConsumerState<MyTripsScreen> {
  final _search = TextEditingController();
  _Sort _sort = _Sort.date;
  bool _showSearch = false;

  @override
  void dispose() {
    _search.dispose();
    super.dispose();
  }

  List<Trip> _apply(List<Trip> trips, _TripTab tab) {
    final q = _search.text.trim().toLowerCase();
    final list = trips
        .where(tab.matches)
        .where(
          (t) =>
              q.isEmpty ||
              t.title.toLowerCase().contains(q) ||
              t.destination.toLowerCase().contains(q),
        )
        .toList();
    switch (_sort) {
      case _Sort.date:
        list.sort(
          (a, b) => tab == _TripTab.completed || tab == _TripTab.archived
              ? b.startDate.compareTo(a.startDate)
              : a.startDate.compareTo(b.startDate),
        );
      case _Sort.name:
        list.sort((a, b) => a.title.compareTo(b.title));
      case _Sort.budget:
        list.sort((a, b) => b.budgetCents.compareTo(a.budgetCents));
    }
    return list;
  }

  @override
  Widget build(BuildContext context) {
    final trips = ref.watch(myTripsProvider);
    final invites = ref.watch(myInvitationsProvider);
    final initialTab = trips.any(_TripTab.ongoing.matches) ? 1 : 0;

    return DefaultTabController(
      length: _TripTab.values.length,
      initialIndex: initialTab,
      child: Scaffold(
        appBar: AppBar(
          title: _showSearch
              ? TextField(
                  controller: _search,
                  autofocus: true,
                  onChanged: (_) => setState(() {}),
                  decoration: const InputDecoration(
                    hintText: 'Search your trips',
                    isDense: true,
                    prefixIcon: Icon(LucideIcons.search, size: 18),
                  ),
                )
              : const Text('My Trips'),
          actions: [
            IconButton(
              tooltip: _showSearch ? 'Close search' : 'Search',
              icon: Icon(_showSearch ? LucideIcons.x : LucideIcons.search),
              onPressed: () => setState(() {
                _showSearch = !_showSearch;
                if (!_showSearch) _search.clear();
              }),
            ),
            PopupMenuButton<_Sort>(
              tooltip: 'Sort',
              icon: const Icon(LucideIcons.arrowUpDown),
              initialValue: _sort,
              onSelected: (s) => setState(() => _sort = s),
              itemBuilder: (_) => const [
                PopupMenuItem(value: _Sort.date, child: Text('Sort by date')),
                PopupMenuItem(value: _Sort.name, child: Text('Sort by name')),
                PopupMenuItem(
                  value: _Sort.budget,
                  child: Text('Sort by budget'),
                ),
              ],
            ),
          ],
          bottom: TabBar(
            isScrollable: true,
            tabAlignment: TabAlignment.start,
            tabs: [
              for (final tab in _TripTab.values)
                Tab(text: '${tab.label} (${trips.where(tab.matches).length})'),
            ],
          ),
        ),
        floatingActionButton: FloatingActionButton.extended(
          heroTag: 'new-trip',
          onPressed: () => context.push(AppRoutes.createTrip),
          icon: const Icon(LucideIcons.plus),
          label: const Text('New trip'),
        ),
        body: Column(
          children: [
            if (invites.isNotEmpty)
              Padding(
                padding: const EdgeInsets.fromLTRB(20, 12, 20, 0),
                child: AppCard(
                  color: context.palette.infoContainer,
                  borderColor: Colors.transparent,
                  onTap: () => context.push(AppRoutes.invitations),
                  padding: const EdgeInsets.all(12),
                  child: Row(
                    children: [
                      Icon(LucideIcons.mailCheck, color: context.palette.info),
                      const SizedBox(width: 10),
                      Expanded(
                        child: Text(
                          'You have ${invites.length} pending trip '
                          'invitation${invites.length == 1 ? '' : 's'}',
                          style: context.text.titleSmall?.copyWith(
                            color: context.palette.info,
                          ),
                        ),
                      ),
                      Icon(
                        LucideIcons.chevronRight,
                        size: 18,
                        color: context.palette.info,
                      ),
                    ],
                  ),
                ),
              ),
            Expanded(
              child: TabBarView(
                children: [
                  for (final tab in _TripTab.values)
                    _TripList(
                      tab: tab,
                      trips: _apply(trips, tab),
                      searching: _search.text.isNotEmpty,
                    ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _TripList extends ConsumerWidget {
  const _TripList({
    required this.tab,
    required this.trips,
    required this.searching,
  });

  final _TripTab tab;
  final List<Trip> trips;
  final bool searching;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    if (trips.isEmpty) {
      final (title, message) = searching
          ? ('No matching trips', 'Try another name or destination.')
          : switch (tab) {
              _TripTab.upcoming => (
                'No upcoming trips',
                'Plan your next adventure and invite your friends.',
              ),
              _TripTab.ongoing => (
                'Nothing happening right now',
                'Trips appear here while they are in progress.',
              ),
              _TripTab.completed => (
                'No completed trips yet',
                'Finished trips and their expense history live here.',
              ),
              _TripTab.cancelled => (
                'No cancelled trips',
                "Good news — nothing's been called off.",
              ),
              _TripTab.archived => (
                'No archived trips',
                'Archive trips from their settings to tidy up this list.',
              ),
            };
      return SingleChildScrollView(
        child: EmptyState(
          icon: tab.icon,
          title: title,
          message: message,
          actionLabel: tab == _TripTab.upcoming && !searching
              ? 'Create a trip'
              : null,
          onAction: () => context.push(AppRoutes.createTrip),
        ),
      );
    }
    return SimulatedLoad(
      child: RefreshIndicator(
        onRefresh: () => ref.read(backendProvider).refresh(),
        child: ListView.separated(
          padding: const EdgeInsets.fromLTRB(20, 16, 20, 100),
          itemCount: trips.length,
          separatorBuilder: (_, _) => const SizedBox(height: 14),
          itemBuilder: (context, i) => TripCard(
            trip: trips[i],
            onTap: () => context.push(AppRoutes.trip(trips[i].id)),
            onOpenChat: () => context.push(AppRoutes.tripChat(trips[i].id)),
          ),
        ),
      ),
    );
  }
}
