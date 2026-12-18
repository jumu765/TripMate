import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:material_ui/material_ui.dart';

import '../../../app/not_found_screen.dart';
import '../../../app/routes.dart';
import '../../../core/theme/app_colors.dart';
import '../../../core/theme/app_theme.dart';
import '../../../core/utils/formatters.dart';
import '../../../core/widgets/form_scroll_view.dart';
import '../../../core/widgets/states.dart';
import '../../../data/models/trip.dart';
import '../data/explore_models.dart';
import '../data/explore_providers.dart';
import '../logic/explore_logic.dart';

/// Budget estimator for a destination. Every amount is entered by the
/// traveller: TripMate does not suggest prices it has not verified.
class ExploreBudgetScreen extends ConsumerWidget {
  const ExploreBudgetScreen({super.key, required this.destinationId});
  final String destinationId;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    return ref
        .watch(exploreDestinationProvider(destinationId))
        .when(
          loading: () => Scaffold(appBar: AppBar(), body: const SkeletonList()),
          error: (e, _) => Scaffold(
            appBar: AppBar(),
            body: ErrorState(
              message: "Couldn't load this destination.",
              onRetry: () => ref.invalidate(exploreCatalogProvider),
            ),
          ),
          data: (d) => d == null
              ? const NotFoundScreen(title: 'Destination not found')
              : _BudgetForm(destination: d),
        );
  }
}

class _BudgetForm extends StatefulWidget {
  const _BudgetForm({required this.destination});
  final ExploreDestination destination;

  @override
  State<_BudgetForm> createState() => _BudgetFormState();
}

class _BudgetFormState extends State<_BudgetForm> {
  final _travellers = TextEditingController(text: '2');
  final _nights = TextEditingController(text: '2');
  final _stay = TextEditingController();
  final _food = TextEditingController();
  final _transport = TextEditingController();
  final _activities = TextEditingController();
  final _other = TextEditingController();
  int _contingency = 10;

  List<TextEditingController> get _all => [
    _travellers,
    _nights,
    _stay,
    _food,
    _transport,
    _activities,
    _other,
  ];

  @override
  void dispose() {
    for (final c in _all) {
      c.dispose();
    }
    super.dispose();
  }

  int _int(TextEditingController c) => int.tryParse(c.text.trim()) ?? 0;
  int _money(TextEditingController c) => Money.parse(c.text.trim()) ?? 0;

  TripBudgetEstimate get _estimate => TripBudgetEstimate.of(
    TripBudgetInput(
      travellers: _int(_travellers),
      nights: _int(_nights),
      stayPerNightCents: _money(_stay),
      foodPerPersonPerDayCents: _money(_food),
      transportPerPersonCents: _money(_transport),
      activitiesPerPersonCents: _money(_activities),
      otherCents: _money(_other),
      contingencyPercent: _contingency,
    ),
  );

  @override
  Widget build(BuildContext context) {
    final d = widget.destination;
    final e = _estimate;
    return Scaffold(
      appBar: AppBar(title: const Text('Budget estimator')),
      body: FormScrollView(
        padding: const EdgeInsets.fromLTRB(20, 8, 20, 32),
        children: [
          Text('Trip to ${d.name}', style: context.text.titleLarge),
          const SizedBox(height: 6),
          Container(
            padding: const EdgeInsets.all(12),
            decoration: BoxDecoration(
              color: context.palette.infoContainer,
              borderRadius: BorderRadius.circular(AppRadius.md),
            ),
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Icon(LucideIcons.info, size: 18, color: context.palette.info),
                const SizedBox(width: 10),
                const Expanded(
                  child: Text(
                    'Enter prices from quotes you collect. TripMate does not '
                    'suggest prices because they change often and we have not '
                    'verified them.',
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(height: 18),
          Row(
            children: [
              Expanded(
                child: _field(
                  'Travellers',
                  _travellers,
                  const Key('budget-travellers'),
                  digitsOnly: true,
                ),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: _field(
                  'Nights',
                  _nights,
                  const Key('budget-nights'),
                  digitsOnly: true,
                ),
              ),
            ],
          ),
          _field(
            'Accommodation per night (whole group)',
            _stay,
            const Key('budget-stay'),
          ),
          _field('Food per person per day', _food, const Key('budget-food')),
          _field(
            'Return transport per person',
            _transport,
            const Key('budget-transport'),
          ),
          _field(
            'Tickets, guides and boats per person',
            _activities,
            const Key('budget-activities'),
          ),
          _field('Other (whole group)', _other, const Key('budget-other')),
          const SizedBox(height: 8),
          Text('Contingency: $_contingency %', style: context.text.titleSmall),
          Slider(
            key: const Key('budget-contingency'),
            value: _contingency.toDouble(),
            max: 30,
            divisions: 6,
            label: '$_contingency %',
            onChanged: (v) => setState(() => _contingency = v.round()),
          ),
          const SizedBox(height: 8),
          _Summary(estimate: e),
          const SizedBox(height: 18),
          FilledButton.icon(
            key: const Key('budget-create-trip'),
            onPressed: e.totalCents <= 0
                ? null
                : () => context.push(
                    AppRoutes.createTripFor(
                      destination: d.tripDestination,
                      category: TripCategory.values.byName(
                        tripCategoryNameFor(d.primaryCategoryId),
                      ),
                      budgetCents: e.totalCents,
                    ),
                  ),
            icon: const Icon(LucideIcons.plane),
            label: const Text('Plan a trip with this budget'),
          ),
        ],
      ),
    );
  }

  Widget _field(
    String label,
    TextEditingController c,
    Key key, {
    bool digitsOnly = false,
  }) => Padding(
    padding: const EdgeInsets.only(bottom: 12),
    child: TextField(
      key: key,
      controller: c,
      keyboardType: digitsOnly
          ? TextInputType.number
          : const TextInputType.numberWithOptions(decimal: true),
      inputFormatters: [
        if (digitsOnly)
          FilteringTextInputFormatter.digitsOnly
        else
          FilteringTextInputFormatter.allow(RegExp(r'[0-9.]')),
        LengthLimitingTextInputFormatter(digitsOnly ? 3 : 12),
      ],
      decoration: InputDecoration(
        labelText: label,
        prefixText: digitsOnly ? null : '${Money.symbol} ',
      ),
      onChanged: (_) => setState(() {}),
    ),
  );
}

class _Summary extends StatelessWidget {
  const _Summary({required this.estimate});
  final TripBudgetEstimate estimate;

  @override
  Widget build(BuildContext context) {
    final e = estimate;
    Widget line(String label, int cents) => Padding(
      padding: const EdgeInsets.symmetric(vertical: 3),
      child: Row(
        children: [
          Expanded(child: Text(label, style: context.text.bodyMedium)),
          Text(Money.format(cents), style: context.text.bodyMedium),
        ],
      ),
    );
    return Container(
      key: const Key('budget-summary'),
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(AppRadius.lg),
        border: Border.all(color: context.colors.outlineVariant),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text(
            '${e.travellers} ${e.travellers == 1 ? 'traveller' : 'travellers'}'
            ' · ${e.days} ${e.days == 1 ? 'day' : 'days'}',
            style: context.text.labelLarge?.copyWith(
              color: context.palette.muted,
            ),
          ),
          const SizedBox(height: 8),
          line('Accommodation', e.stayCents),
          line('Food', e.foodCents),
          line('Transport', e.transportCents),
          line('Tickets, guides and boats', e.activitiesCents),
          line('Other', e.otherCents),
          line('Contingency', e.contingencyCents),
          const Divider(height: 20),
          Row(
            children: [
              Expanded(child: Text('Total', style: context.text.titleMedium)),
              Text(
                Money.format(e.totalCents),
                key: const Key('budget-total'),
                style: context.text.titleLarge?.copyWith(
                  color: AppColors.accent,
                ),
              ),
            ],
          ),
          const SizedBox(height: 4),
          Row(
            children: [
              Expanded(
                child: Text('Per person', style: context.text.bodyMedium),
              ),
              Text(
                Money.format(e.perPersonCents),
                key: const Key('budget-per-person'),
                style: context.text.titleSmall,
              ),
            ],
          ),
        ],
      ),
    );
  }
}
