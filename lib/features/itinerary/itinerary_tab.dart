import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:material_ui/material_ui.dart';

import '../../app/routes.dart';
import '../../core/theme/app_colors.dart';
import '../../core/theme/app_theme.dart';
import '../../core/utils/formatters.dart';
import '../../core/widgets/common.dart';
import '../../core/widgets/states.dart';
import '../../core/widgets/visuals.dart';
import '../../data/models/itinerary_item.dart';
import '../../data/models/trip.dart';
import '../../data/models/trip_member.dart';
import '../../data/repositories/selectors.dart';
import '../trips/widgets/workspace_tab.dart';

/// Day-by-day timeline of a trip's activities.
class ItineraryTab extends ConsumerStatefulWidget {
  const ItineraryTab({super.key, required this.trip, required this.role});

  final Trip trip;
  final TripRole role;

  @override
  ConsumerState<ItineraryTab> createState() => _ItineraryTabState();
}

class _ItineraryTabState extends ConsumerState<ItineraryTab> {
  /// Selected day (1-based), or 0 for all days.
  late int _day = widget.trip.dayNumberOf(DateTime.now()) ?? 0;

  @override
  Widget build(BuildContext context) {
    final trip = widget.trip;
    final items = ref.watch(tripItineraryProvider(trip.id));
    final byDay = <int, List<ItineraryItem>>{};
    final outside = <ItineraryItem>[];
    for (final item in items) {
      final d = trip.dayNumberOf(item.startsAt);
      if (d == null) {
        outside.add(item);
      } else {
        byDay.putIfAbsent(d, () => []).add(item);
      }
    }
    final days = _day == 0
        ? List.generate(trip.durationDays, (i) => i + 1)
        : [_day];
    final totalCost = items.fold(0, (a, i) => a + i.estimatedCostCents);

    return WorkspaceTab(
      storageKey: 'itinerary',
      slivers: [
        SliverToBoxAdapter(
          child: Padding(
            padding: const EdgeInsets.fromLTRB(20, 16, 20, 4),
            child: Row(
              children: [
                Expanded(
                  child: Text(
                    '${items.length} activities · est. ${Money.format(totalCost)}',
                    style: context.text.labelLarge?.copyWith(
                      color: context.palette.muted,
                    ),
                  ),
                ),
              ],
            ),
          ),
        ),
        SliverToBoxAdapter(
          child: SizedBox(
            height: 64,
            child: ListView.separated(
              scrollDirection: Axis.horizontal,
              padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 6),
              itemCount: trip.durationDays + 1,
              separatorBuilder: (_, _) => const SizedBox(width: 8),
              itemBuilder: (context, i) {
                final selected = i == _day;
                final date = trip.startDate.add(Duration(days: i - 1));
                return _DayChip(
                  top: i == 0 ? 'All' : 'Day $i',
                  bottom: i == 0
                      ? '${trip.durationDays} days'
                      : Dates.dayShort(date),
                  selected: selected,
                  isToday: i != 0 && Dates.dateOnly(date) == Dates.today(),
                  onTap: () => setState(() => _day = i),
                );
              },
            ),
          ),
        ),
        if (items.isEmpty)
          SliverToBoxAdapter(
            child: EmptyState(
              icon: LucideIcons.calendarDays,
              title: 'No activities planned',
              message:
                  'Build the day-by-day plan so everyone knows where to be '
                  'and when.',
              actionLabel: 'Add first activity',
              onAction: () => context.push(AppRoutes.addActivity(trip.id)),
              compact: true,
            ),
          )
        else ...[
          for (final d in days) ...[
            SliverToBoxAdapter(
              child: _DayHeader(
                day: d,
                date: trip.startDate.add(Duration(days: d - 1)),
                count: byDay[d]?.length ?? 0,
                onAdd: () => context.push(
                  AppRoutes.addActivity(
                    trip.id,
                    date: trip.startDate.add(Duration(days: d - 1)),
                  ),
                ),
              ),
            ),
            if ((byDay[d] ?? []).isEmpty)
              SliverToBoxAdapter(
                child: Padding(
                  padding: const EdgeInsets.fromLTRB(20, 0, 20, 8),
                  child: Container(
                    padding: const EdgeInsets.all(16),
                    decoration: BoxDecoration(
                      borderRadius: BorderRadius.circular(AppRadius.md),
                      border: Border.all(color: context.colors.outlineVariant),
                    ),
                    child: Text(
                      'Free day — nothing planned yet.',
                      style: context.text.bodyMedium?.copyWith(
                        color: context.palette.muted,
                      ),
                    ),
                  ),
                ),
              )
            else
              SliverList.builder(
                itemCount: byDay[d]!.length,
                itemBuilder: (context, i) => _TimelineItem(
                  item: byDay[d]![i],
                  isLast: i == byDay[d]!.length - 1,
                  onTap: () => context.push(
                    AppRoutes.activity(trip.id, byDay[d]![i].id),
                  ),
                ),
              ),
          ],
          if (_day == 0 && outside.isNotEmpty) ...[
            const SliverToBoxAdapter(
              child: SectionHeader(title: 'Before or after the trip'),
            ),
            SliverList.builder(
              itemCount: outside.length,
              itemBuilder: (context, i) => _TimelineItem(
                item: outside[i],
                isLast: i == outside.length - 1,
                showDate: true,
                onTap: () =>
                    context.push(AppRoutes.activity(trip.id, outside[i].id)),
              ),
            ),
          ],
        ],
      ],
    );
  }
}

class _DayChip extends StatelessWidget {
  const _DayChip({
    required this.top,
    required this.bottom,
    required this.selected,
    required this.isToday,
    required this.onTap,
  });

  final String top;
  final String bottom;
  final bool selected;
  final bool isToday;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final fg = selected ? context.colors.onPrimary : context.colors.onSurface;
    return Semantics(
      selected: selected,
      button: true,
      child: Material(
        color: selected ? context.colors.primary : context.colors.surface,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(AppRadius.md),
          side: BorderSide(
            color: selected
                ? Colors.transparent
                : isToday
                ? AppColors.accent
                : context.colors.outlineVariant,
          ),
        ),
        child: InkWell(
          onTap: onTap,
          borderRadius: BorderRadius.circular(AppRadius.md),
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 14),
            child: Column(
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                Text(
                  top,
                  style: context.text.labelLarge?.copyWith(
                    color: fg,
                    fontWeight: FontWeight.w800,
                  ),
                ),
                Text(
                  isToday && !selected ? 'Today' : bottom,
                  style: context.text.labelSmall?.copyWith(
                    color: selected
                        ? fg.withValues(alpha: 0.8)
                        : isToday
                        ? AppColors.accent
                        : context.palette.muted,
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class _DayHeader extends StatelessWidget {
  const _DayHeader({
    required this.day,
    required this.date,
    required this.count,
    required this.onAdd,
  });

  final int day;
  final DateTime date;
  final int count;
  final VoidCallback onAdd;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.fromLTRB(20, 16, 8, 8),
      child: Row(
        children: [
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
            decoration: BoxDecoration(
              color: context.colors.primary.withValues(alpha: 0.12),
              borderRadius: BorderRadius.circular(AppRadius.sm),
            ),
            child: Text(
              'Day $day',
              style: context.text.labelLarge?.copyWith(
                color: context.colors.primary,
                fontWeight: FontWeight.w800,
              ),
            ),
          ),
          const SizedBox(width: 10),
          Expanded(
            child: Text(
              Dates.weekdayLong(date),
              style: context.text.titleSmall,
            ),
          ),
          TextButton.icon(
            onPressed: onAdd,
            icon: const Icon(LucideIcons.plus, size: 16),
            label: const Text('Add'),
          ),
        ],
      ),
    );
  }
}

class _TimelineItem extends StatelessWidget {
  const _TimelineItem({
    required this.item,
    required this.isLast,
    required this.onTap,
    this.showDate = false,
  });

  final ItineraryItem item;
  final bool isLast;
  final bool showDate;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final visual = item.type.visual;
    final past = (item.endsAt ?? item.startsAt).isBefore(DateTime.now());
    return IntrinsicHeight(
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 20),
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            SizedBox(
              width: 58,
              child: Padding(
                padding: const EdgeInsets.only(top: 14),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      Dates.time(item.startsAt),
                      style: context.text.labelMedium?.copyWith(
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                    if (showDate)
                      Text(
                        Dates.dayShort(item.startsAt),
                        style: context.text.labelSmall?.copyWith(
                          color: context.palette.muted,
                        ),
                      ),
                  ],
                ),
              ),
            ),
            SizedBox(
              width: 24,
              child: Column(
                children: [
                  const SizedBox(height: 16),
                  Container(
                    width: 12,
                    height: 12,
                    decoration: BoxDecoration(
                      shape: BoxShape.circle,
                      color: past ? context.palette.muted : visual.color,
                      border: Border.all(
                        color: Theme.of(context).scaffoldBackgroundColor,
                        width: 2,
                      ),
                    ),
                  ),
                  if (!isLast)
                    Expanded(
                      child: Container(
                        width: 2,
                        color: context.colors.outlineVariant,
                      ),
                    ),
                ],
              ),
            ),
            const SizedBox(width: 8),
            Expanded(
              child: Padding(
                padding: const EdgeInsets.only(bottom: 10),
                child: Opacity(
                  opacity: past ? 0.7 : 1,
                  child: AppCard(
                    onTap: onTap,
                    padding: const EdgeInsets.all(12),
                    child: Row(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        IconBox(
                          icon: visual.icon,
                          color: visual.color,
                          size: 38,
                        ),
                        const SizedBox(width: 10),
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(item.title, style: context.text.titleSmall),
                              const SizedBox(height: 3),
                              Row(
                                children: [
                                  Icon(
                                    LucideIcons.mapPin,
                                    size: 12,
                                    color: context.palette.muted,
                                  ),
                                  const SizedBox(width: 4),
                                  Expanded(
                                    child: Text(
                                      item.location,
                                      maxLines: 1,
                                      overflow: TextOverflow.ellipsis,
                                      style: context.text.bodySmall?.copyWith(
                                        color: context.palette.muted,
                                      ),
                                    ),
                                  ),
                                ],
                              ),
                              if (item.notes.isNotEmpty) ...[
                                const SizedBox(height: 6),
                                Text(
                                  item.notes,
                                  maxLines: 2,
                                  overflow: TextOverflow.ellipsis,
                                  style: context.text.bodySmall,
                                ),
                              ],
                              if (item.estimatedCostCents > 0 ||
                                  item.endsAt != null) ...[
                                const SizedBox(height: 8),
                                Wrap(
                                  spacing: 10,
                                  children: [
                                    if (item.endsAt != null)
                                      _Tag(
                                        icon: LucideIcons.clock,
                                        text:
                                            'until ${Dates.time(item.endsAt!)}',
                                      ),
                                    if (item.estimatedCostCents > 0)
                                      _Tag(
                                        icon: LucideIcons.wallet,
                                        text:
                                            'est. ${Money.format(item.estimatedCostCents)}',
                                      ),
                                  ],
                                ),
                              ],
                            ],
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _Tag extends StatelessWidget {
  const _Tag({required this.icon, required this.text});
  final IconData icon;
  final String text;

  @override
  Widget build(BuildContext context) {
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        Icon(icon, size: 12, color: context.palette.muted),
        const SizedBox(width: 4),
        Text(
          text,
          style: context.text.labelSmall?.copyWith(
            color: context.palette.muted,
          ),
        ),
      ],
    );
  }
}
