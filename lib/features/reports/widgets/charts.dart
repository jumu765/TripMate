import 'package:fl_chart/fl_chart.dart';
import 'package:material_ui/material_ui.dart';

import '../../../core/theme/app_colors.dart';
import '../../../core/utils/formatters.dart';
import '../../../core/widgets/visuals.dart';
import '../../../data/models/expense.dart';

/// Donut chart of spending per category, with a legend.
class CategoryDonut extends StatefulWidget {
  const CategoryDonut({super.key, required this.totals, this.size = 180});

  final Map<ExpenseCategory, int> totals;
  final double size;

  @override
  State<CategoryDonut> createState() => _CategoryDonutState();
}

class _CategoryDonutState extends State<CategoryDonut> {
  int _touched = -1;

  @override
  Widget build(BuildContext context) {
    final entries = widget.totals.entries.where((e) => e.value > 0).toList()
      ..sort((a, b) => b.value.compareTo(a.value));
    final total = entries.fold(0, (a, e) => a + e.value);
    if (total == 0) {
      return SizedBox(
        height: widget.size,
        child: Center(
          child: Text(
            'No spending yet',
            style: context.text.bodyMedium?.copyWith(
              color: context.palette.muted,
            ),
          ),
        ),
      );
    }
    final touched = _touched >= 0 && _touched < entries.length
        ? entries[_touched]
        : null;

    return Column(
      children: [
        SizedBox(
          height: widget.size,
          child: Stack(
            alignment: Alignment.center,
            children: [
              PieChart(
                PieChartData(
                  sectionsSpace: 2,
                  centerSpaceRadius: widget.size * 0.3,
                  pieTouchData: PieTouchData(
                    touchCallback: (event, response) {
                      setState(() {
                        _touched =
                            !event.isInterestedForInteractions ||
                                response?.touchedSection == null
                            ? -1
                            : response!.touchedSection!.touchedSectionIndex;
                      });
                    },
                  ),
                  sections: [
                    for (var i = 0; i < entries.length; i++)
                      PieChartSectionData(
                        value: entries[i].value.toDouble(),
                        color: entries[i].key.visual.color,
                        radius: i == _touched
                            ? widget.size * 0.2
                            : widget.size * 0.16,
                        showTitle: false,
                      ),
                  ],
                ),
              ),
              Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Text(
                    touched?.key.label ?? 'Total',
                    style: context.text.labelSmall?.copyWith(
                      color: context.palette.muted,
                    ),
                  ),
                  Text(
                    Money.compact(touched?.value ?? total),
                    style: context.text.titleMedium?.copyWith(
                      fontWeight: FontWeight.w800,
                    ),
                  ),
                ],
              ),
            ],
          ),
        ),
        const SizedBox(height: 16),
        for (final e in entries)
          Padding(
            padding: const EdgeInsets.symmetric(vertical: 5),
            child: Row(
              children: [
                Container(
                  width: 10,
                  height: 10,
                  decoration: BoxDecoration(
                    color: e.key.visual.color,
                    borderRadius: BorderRadius.circular(3),
                  ),
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: Text(e.key.label, style: context.text.bodyMedium),
                ),
                Text(
                  '${(e.value * 100 / total).round()}%',
                  style: context.text.labelMedium?.copyWith(
                    color: context.palette.muted,
                  ),
                ),
                const SizedBox(width: 12),
                SizedBox(
                  width: 84,
                  child: Text(
                    Money.format(e.value),
                    textAlign: TextAlign.end,
                    style: context.text.labelLarge,
                  ),
                ),
              ],
            ),
          ),
      ],
    );
  }
}

/// One bar group entry for [GroupedBarChart].
class BarEntry {
  const BarEntry(this.label, this.values);
  final String label;

  /// Values in paisa, one per series.
  final List<int> values;
}

/// Simple grouped bar chart (e.g. paid vs share per member).
class GroupedBarChart extends StatelessWidget {
  const GroupedBarChart({
    super.key,
    required this.entries,
    required this.seriesColors,
    required this.seriesLabels,
    this.height = 220,
  });

  final List<BarEntry> entries;
  final List<Color> seriesColors;
  final List<String> seriesLabels;
  final double height;

  @override
  Widget build(BuildContext context) {
    final maxValue = entries
        .expand((e) => e.values)
        .fold(0, (a, b) => a > b ? a : b);
    final maxY = maxValue == 0 ? 100.0 : maxValue / 100 * 1.15;
    final barWidth = entries.length > 6 ? 8.0 : 12.0;

    return Column(
      children: [
        Row(
          children: [
            for (var i = 0; i < seriesLabels.length; i++) ...[
              Container(
                width: 10,
                height: 10,
                decoration: BoxDecoration(
                  color: seriesColors[i],
                  borderRadius: BorderRadius.circular(3),
                ),
              ),
              const SizedBox(width: 6),
              Text(seriesLabels[i], style: context.text.labelMedium),
              const SizedBox(width: 16),
            ],
          ],
        ),
        const SizedBox(height: 16),
        SizedBox(
          height: height,
          child: BarChart(
            BarChartData(
              maxY: maxY,
              alignment: BarChartAlignment.spaceAround,
              borderData: FlBorderData(show: false),
              gridData: FlGridData(
                drawVerticalLine: false,
                horizontalInterval: maxY / 4,
                getDrawingHorizontalLine: (_) => FlLine(
                  color: context.colors.outlineVariant,
                  strokeWidth: 1,
                  dashArray: [4, 4],
                ),
              ),
              titlesData: FlTitlesData(
                topTitles: const AxisTitles(),
                rightTitles: const AxisTitles(),
                leftTitles: AxisTitles(
                  sideTitles: SideTitles(
                    showTitles: true,
                    reservedSize: 44,
                    interval: maxY / 4,
                    getTitlesWidget: (value, meta) => SideTitleWidget(
                      meta: meta,
                      child: Text(
                        Money.compact((value * 100).round()),
                        style: context.text.labelSmall?.copyWith(
                          color: context.palette.muted,
                          fontSize: 10,
                        ),
                      ),
                    ),
                  ),
                ),
                bottomTitles: AxisTitles(
                  sideTitles: SideTitles(
                    showTitles: true,
                    reservedSize: 28,
                    getTitlesWidget: (value, meta) {
                      final i = value.toInt();
                      if (i < 0 || i >= entries.length) {
                        return const SizedBox.shrink();
                      }
                      return SideTitleWidget(
                        meta: meta,
                        child: Text(
                          entries[i].label,
                          style: context.text.labelSmall,
                        ),
                      );
                    },
                  ),
                ),
              ),
              barTouchData: BarTouchData(
                touchTooltipData: BarTouchTooltipData(
                  getTooltipColor: (_) => context.colors.inverseSurface,
                  getTooltipItem: (group, groupIndex, rod, rodIndex) =>
                      BarTooltipItem(
                        '${seriesLabels[rodIndex]}\n'
                        '${Money.format((rod.toY * 100).round())}',
                        TextStyle(
                          color: context.colors.onInverseSurface,
                          fontWeight: FontWeight.w600,
                          fontSize: 12,
                        ),
                      ),
                ),
              ),
              barGroups: [
                for (var i = 0; i < entries.length; i++)
                  BarChartGroupData(
                    x: i,
                    barsSpace: 4,
                    barRods: [
                      for (var s = 0; s < entries[i].values.length; s++)
                        BarChartRodData(
                          toY: entries[i].values[s] / 100,
                          color: seriesColors[s],
                          width: barWidth,
                          borderRadius: const BorderRadius.vertical(
                            top: Radius.circular(4),
                          ),
                        ),
                    ],
                  ),
              ],
            ),
          ),
        ),
      ],
    );
  }
}
