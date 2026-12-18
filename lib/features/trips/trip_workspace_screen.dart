import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:material_ui/material_ui.dart';

import '../../app/not_found_screen.dart';
import '../../app/routes.dart';
import '../../core/theme/app_colors.dart';
import '../../core/utils/formatters.dart';
import '../../core/widgets/badges.dart';
import '../../core/widgets/states.dart';
import '../../core/widgets/trip_cover.dart';
import '../../core/widgets/user_avatar.dart';
import '../../data/models/trip.dart';
import '../../data/models/trip_member.dart';
import '../../data/repositories/selectors.dart';
import '../expenses/trip_expenses_tab.dart';
import '../itinerary/itinerary_tab.dart';
import '../members/members_tab.dart';
import '../settlements/settlements_tab.dart';
import '../chat/trip_chat_view.dart';
import 'tabs/overview_tab.dart';
import 'tabs/settings_tab.dart';

/// The sections of a trip. The workspace (and so the Group Chat tab) opens
/// only for active members.
enum WorkspaceSection {
  overview('Overview', LucideIcons.layoutDashboard),
  itinerary('Itinerary', LucideIcons.calendarDays),
  members('Members', LucideIcons.users),
  expenses('Expenses', LucideIcons.receipt),
  chat('Group Chat', LucideIcons.messagesSquare),
  settlements('Settlements', LucideIcons.handCoins),
  settings('Settings', LucideIcons.settings);

  const WorkspaceSection(this.label, this.icon);
  final String label;
  final IconData icon;

  static WorkspaceSection fromName(String? name) => WorkspaceSection.values
      .firstWhere((s) => s.name == name, orElse: () => overview);
}

class TripWorkspaceScreen extends ConsumerStatefulWidget {
  const TripWorkspaceScreen({super.key, required this.tripId, this.initialTab});

  final String tripId;
  final String? initialTab;

  @override
  ConsumerState<TripWorkspaceScreen> createState() =>
      _TripWorkspaceScreenState();
}

class _TripWorkspaceScreenState extends ConsumerState<TripWorkspaceScreen>
    with SingleTickerProviderStateMixin {
  late final TabController _tabs = TabController(
    length: WorkspaceSection.values.length,
    vsync: this,
    initialIndex: WorkspaceSection.fromName(widget.initialTab).index,
  )..addListener(_onTabChanged);

  void _onTabChanged() {
    if (!_tabs.indexIsChanging) setState(() {});
  }

  @override
  void dispose() {
    _tabs.dispose();
    super.dispose();
  }

  void goTo(WorkspaceSection section) => _tabs.animateTo(section.index);

  Widget? _fab(Trip trip, TripRole role) {
    if (trip.status == TripStatus.cancelled || trip.isArchived) return null;
    final section = WorkspaceSection.values[_tabs.index];
    final (IconData, String, String)? spec = switch (section) {
      WorkspaceSection.itinerary => (
        LucideIcons.calendarPlus,
        'Add activity',
        AppRoutes.addActivity(trip.id),
      ),
      WorkspaceSection.members when role.canManageMembers => (
        LucideIcons.userPlus,
        'Invite',
        AppRoutes.inviteMember(trip.id),
      ),
      WorkspaceSection.expenses || WorkspaceSection.overview => (
        LucideIcons.plus,
        'Add expense',
        AppRoutes.addExpenseFor(trip.id),
      ),
      WorkspaceSection.settlements => (
        LucideIcons.handCoins,
        'Record payment',
        AppRoutes.recordSettlement(trip.id),
      ),
      _ => null,
    };
    if (spec == null) return null;
    return FloatingActionButton.extended(
      heroTag: 'workspace-fab',
      onPressed: () => context.push(spec.$3),
      icon: Icon(spec.$1),
      label: Text(spec.$2),
    );
  }

  @override
  Widget build(BuildContext context) {
    final trip = ref.watch(tripByIdProvider(widget.tripId));
    if (trip == null) {
      return const NotFoundScreen(
        title: 'Trip not found',
        message: 'This trip may have been deleted.',
      );
    }
    final role = ref.watch(myRoleProvider(trip.id));

    // UI mirror of the database rule: only active members can open a trip.
    // The real enforcement will be Supabase Row Level Security.
    if (role == null) {
      return Scaffold(
        appBar: AppBar(),
        body: EmptyState(
          icon: LucideIcons.lock,
          title: 'Members only',
          message:
              'You need to be a member of "${trip.title}" to see its '
              'itinerary, members and expenses.',
          actionLabel: trip.visibility == TripVisibility.public
              ? 'View public trip page'
              : null,
          onAction: () =>
              context.pushReplacement(AppRoutes.exploreTrip(trip.id)),
        ),
      );
    }

    return Scaffold(
      floatingActionButton: _fab(trip, role),
      body: NestedScrollView(
        headerSliverBuilder: (context, innerScrolled) => [
          SliverOverlapAbsorber(
            handle: NestedScrollView.sliverOverlapAbsorberHandleFor(context),
            sliver: _WorkspaceHeader(
              trip: trip,
              role: role,
              tabs: _tabs,
              forceElevated: innerScrolled,
            ),
          ),
        ],
        body: TabBarView(
          controller: _tabs,
          children: [
            OverviewTab(trip: trip, role: role, onNavigate: goTo),
            ItineraryTab(trip: trip, role: role),
            MembersTab(trip: trip, role: role),
            TripExpensesTab(trip: trip, role: role),
            _ChatTab(
              trip: trip,
              onOpenDetails: () => goTo(WorkspaceSection.overview),
            ),
            SettlementsTab(trip: trip, role: role),
            TripSettingsTab(trip: trip, role: role),
          ],
        ),
      ),
    );
  }
}

class _WorkspaceHeader extends ConsumerWidget {
  const _WorkspaceHeader({
    required this.trip,
    required this.role,
    required this.tabs,
    required this.forceElevated,
  });

  final Trip trip;
  final TripRole role;
  final TabController tabs;
  final bool forceElevated;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final unread = ref.watch(tripChatUnreadProvider(trip.id));
    final members = ref.watch(activeMembersProvider(trip.id));
    final owner = ref.watch(userByIdProvider(trip.ownerId));
    final bg = Theme.of(context).scaffoldBackgroundColor;

    return SliverAppBar(
      pinned: true,
      expandedHeight: 300,
      forceElevated: forceElevated,
      backgroundColor: bg,
      title: Text(trip.title, maxLines: 1, overflow: TextOverflow.ellipsis),
      actions: [
        if (role.canEditTrip)
          IconButton(
            tooltip: 'Edit trip',
            icon: const Icon(LucideIcons.pencil),
            onPressed: () => context.push(AppRoutes.editTrip(trip.id)),
          ),
      ],
      flexibleSpace: FlexibleSpaceBar(
        collapseMode: CollapseMode.pin,
        background: Padding(
          padding: const EdgeInsets.only(bottom: 48),
          child: Stack(
            fit: StackFit.expand,
            children: [
              TripCover(trip: trip, height: 252),
              // Fade the toolbar area so the title stays readable.
              DecoratedBox(
                decoration: BoxDecoration(
                  gradient: LinearGradient(
                    begin: Alignment.topCenter,
                    end: Alignment.center,
                    colors: [
                      bg.withValues(alpha: 0.95),
                      bg.withValues(alpha: 0),
                    ],
                  ),
                ),
              ),
              Positioned(
                left: 20,
                right: 20,
                bottom: 16,
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      children: [
                        TripStatusBadge(trip.status, onImage: true),
                        if (trip.isArchived) ...[
                          const SizedBox(width: 6),
                          StatusPill(
                            label: 'Archived',
                            icon: LucideIcons.archive,
                            color: Colors.white,
                            background: Colors.black.withValues(alpha: 0.35),
                          ),
                        ],
                        const SizedBox(width: 6),
                        StatusPill(
                          label: 'You: ${role.label}',
                          color: Colors.white,
                          background: Colors.white.withValues(alpha: 0.22),
                        ),
                      ],
                    ),
                    const SizedBox(height: 8),
                    Row(
                      children: [
                        const Icon(
                          LucideIcons.mapPin,
                          size: 14,
                          color: Colors.white,
                        ),
                        const SizedBox(width: 4),
                        Expanded(
                          child: Text(
                            trip.destination,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: context.text.bodyMedium?.copyWith(
                              color: Colors.white,
                              fontWeight: FontWeight.w600,
                            ),
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 4),
                    Row(
                      children: [
                        const Icon(
                          LucideIcons.calendarDays,
                          size: 14,
                          color: Colors.white70,
                        ),
                        const SizedBox(width: 4),
                        Text(
                          '${Dates.range(trip.startDate, trip.endDate)} · ${trip.durationDays} days',
                          style: context.text.bodySmall?.copyWith(
                            color: Colors.white70,
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 10),
                    Row(
                      children: [
                        AvatarStack(
                          userIds: members.map((m) => m.userId).toList(),
                          size: 26,
                          max: 5,
                        ),
                        const SizedBox(width: 8),
                        Expanded(
                          child: Text(
                            '${members.length} members · organised by ${owner?.name ?? 'unknown'}',
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: context.text.labelMedium?.copyWith(
                              color: Colors.white,
                            ),
                          ),
                        ),
                      ],
                    ),
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
      bottom: PreferredSize(
        preferredSize: const Size.fromHeight(48),
        child: ColoredBox(
          color: bg,
          child: TabBar(
            controller: tabs,
            isScrollable: true,
            tabAlignment: TabAlignment.start,
            tabs: [
              for (final s in WorkspaceSection.values)
                Tab(
                  height: 48,
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Icon(s.icon, size: 16),
                      const SizedBox(width: 6),
                      Text(s.label),
                      if (s == WorkspaceSection.chat && unread > 0) ...[
                        const SizedBox(width: 6),
                        _UnreadBadge(unread),
                      ],
                    ],
                  ),
                ),
            ],
          ),
        ),
      ),
    );
  }
}

/// The Group Chat tab: the chat fills the space under the trip header.
class _ChatTab extends StatelessWidget {
  const _ChatTab({required this.trip, required this.onOpenDetails});
  final Trip trip;
  final VoidCallback onOpenDetails;

  @override
  Widget build(BuildContext context) {
    return SafeArea(
      top: false,
      bottom: false,
      child: Builder(
        builder: (context) => CustomScrollView(
          key: const PageStorageKey<String>('chat'),
          slivers: [
            SliverOverlapInjector(
              handle: NestedScrollView.sliverOverlapAbsorberHandleFor(context),
            ),
            SliverFillRemaining(
              hasScrollBody: true,
              child: TripChatView(trip: trip, onOpenDetails: onOpenDetails),
            ),
          ],
        ),
      ),
    );
  }
}

class _UnreadBadge extends StatelessWidget {
  const _UnreadBadge(this.count);
  final int count;

  @override
  Widget build(BuildContext context) {
    return Container(
      key: const Key('chat-unread-badge'),
      padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 1),
      decoration: BoxDecoration(
        color: context.colors.error,
        borderRadius: BorderRadius.circular(10),
      ),
      child: Text(
        count > 99 ? '99+' : '$count',
        semanticsLabel: '$count unread',
        style: context.text.labelSmall?.copyWith(
          color: context.colors.onError,
          fontWeight: FontWeight.w700,
        ),
      ),
    );
  }
}

/// Small helper used by tabs to show "you are viewing as" hints.
class ReadOnlyHint extends StatelessWidget {
  const ReadOnlyHint(this.message, {super.key});
  final String message;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.fromLTRB(20, 12, 20, 0),
      child: Row(
        children: [
          Icon(LucideIcons.lock, size: 14, color: context.palette.muted),
          const SizedBox(width: 6),
          Expanded(
            child: Text(
              message,
              style: context.text.labelSmall?.copyWith(
                color: context.palette.muted,
              ),
            ),
          ),
        ],
      ),
    );
  }
}
