import 'dart:math' as math;
import 'package:fl_chart/fl_chart.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../../../../core/database/dtos/trend_bar_data.dart';
import '../../../../core/utils/locale_provider.dart';
import '../../../expense_entry/data/budget_providers.dart';
import '../../data/dashboard_providers.dart';

class TrendBarChart extends ConsumerStatefulWidget {
  const TrendBarChart({super.key});

  @override
  ConsumerState<TrendBarChart> createState() => _TrendBarChartState();
}

class _TrendBarChartState extends ConsumerState<TrendBarChart> {
  int? _selectedBarIndex;

  @override
  Widget build(BuildContext context) {
    final trendsAsync = ref.watch(trendTotalsProvider);
    final activeFilter = ref.watch(timeFilterProvider);
    final budget = ref.watch(budgetEngineProvider);

    return trendsAsync.when(
      loading: () => const Center(child: CircularProgressIndicator()),
      error: (e, s) =>
          Center(child: Text('${ref.watch(trProvider('error_prefix'))}$e')),
      data: (trends) {
        if (trends.isEmpty) {
          return Center(child: Text(ref.watch(trProvider('no_trend_data'))));
        }

        final maxSpent = trends
            .map((t) => t.total)
            .reduce((a, b) => a > b ? a : b);
        final showDailyLimitLine =
            activeFilter == 'This Week' &&
            budget.hasBudget &&
            budget.dailyLimit > 0;
        final chartCeiling = showDailyLimitLine
            ? math.max(maxSpent, budget.dailyLimit)
            : maxSpent;
        final maxY = chartCeiling == 0 ? 100.0 : chartCeiling * 1.28;

        final activeIndex =
            (_selectedBarIndex != null &&
                _selectedBarIndex! >= 0 &&
                _selectedBarIndex! < trends.length)
            ? _selectedBarIndex!
            : trends.length - 1;
        final activeBar = trends[activeIndex];

        return Column(
          children: [
            // Selected/Latest period summary pill
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
              decoration: BoxDecoration(
                color: Theme.of(
                  context,
                ).colorScheme.surfaceContainerHighest.withValues(alpha: 0.45),
                borderRadius: BorderRadius.circular(14),
              ),
              child: Row(
                children: [
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          activeBar.label,
                          style: TextStyle(
                            fontSize: 12,
                            fontWeight: FontWeight.w600,
                            color: Theme.of(
                              context,
                            ).colorScheme.onSurfaceVariant,
                          ),
                        ),
                        const SizedBox(height: 2),
                        Text(
                          '${activeBar.total.toStringAsFixed(2)} ETB',
                          style: const TextStyle(
                            fontSize: 18,
                            fontWeight: FontWeight.bold,
                          ),
                        ),
                      ],
                    ),
                  ),
                  if (activeBar.periodStart != null &&
                      activeBar.periodEnd != null)
                    TextButton.icon(
                      icon: const Icon(Icons.pie_chart_outline, size: 16),
                      label: Text(ref.watch(trProvider('breakdown'))),
                      onPressed: () {
                        ref
                            .read(customInspectWindowProvider.notifier)
                            .state = PeriodWindow(
                          start: activeBar.periodStart,
                          end: activeBar.periodEnd,
                          label: activeBar.label,
                        );
                        ref.read(chartTypeProvider.notifier).state = 'Pie';
                      },
                    ),
                ],
              ),
            ),
            const SizedBox(height: 16),

            // Horizontally scrollable full-history chart anchored at newest bar
            Expanded(
              child: LayoutBuilder(
                builder: (context, constraints) {
                  const double slotWidth = 56.0;
                  final double chartWidth = math.max(
                    constraints.maxWidth,
                    trends.length * slotWidth,
                  );

                  return SingleChildScrollView(
                    scrollDirection: Axis.horizontal,
                    reverse: true,
                    child: SizedBox(
                      width: chartWidth,
                      child: Padding(
                        padding: const EdgeInsets.only(top: 12, right: 8),
                        child: _buildBarChart(
                          context: context,
                          trends: trends,
                          maxY: maxY,
                          activeIndex: activeIndex,
                          showDailyLimitLine: showDailyLimitLine,
                          dailyLimit: budget.dailyLimit,
                        ),
                      ),
                    ),
                  );
                },
              ),
            ),
          ],
        );
      },
    );
  }

  Widget _buildBarChart({
    required BuildContext context,
    required List<TrendBarData> trends,
    required double maxY,
    required int activeIndex,
    required bool showDailyLimitLine,
    required double dailyLimit,
  }) {
    final primaryColor = Theme.of(context).colorScheme.primary;
    final secondaryColor = Theme.of(context).colorScheme.secondary;

    return BarChart(
      BarChartData(
        alignment: BarChartAlignment.spaceAround,
        maxY: maxY,
        gridData: const FlGridData(show: false),
        borderData: FlBorderData(show: false),
        extraLinesData: showDailyLimitLine
            ? ExtraLinesData(
                horizontalLines: [
                  HorizontalLine(
                    y: dailyLimit,
                    color: secondaryColor.withValues(alpha: 0.65),
                    strokeWidth: 1.5,
                    dashArray: [6, 4],
                    label: HorizontalLineLabel(
                      show: true,
                      alignment: Alignment.topRight,
                      style: TextStyle(
                        fontSize: 10,
                        fontWeight: FontWeight.w600,
                        color: secondaryColor,
                      ),
                      labelResolver: (_) => dailyLimit.toStringAsFixed(0),
                    ),
                  ),
                ],
              )
            : const ExtraLinesData(),
        barTouchData: BarTouchData(
          enabled: true,
          touchCallback: (event, response) {
            if (event is FlTapUpEvent && response?.spot != null) {
              setState(() {
                _selectedBarIndex = response!.spot!.touchedBarGroupIndex;
              });
            }
          },
          touchTooltipData: BarTouchTooltipData(
            getTooltipColor: (group) => Colors.transparent,
            tooltipPadding: EdgeInsets.zero,
            tooltipMargin: 4,
            getTooltipItem: (group, groupIndex, rod, rodIndex) {
              if (rod.toY == 0) return null;
              final isSelected = groupIndex == activeIndex;
              return BarTooltipItem(
                rod.toY.toStringAsFixed(0),
                TextStyle(
                  color: isSelected
                      ? primaryColor
                      : Theme.of(context).colorScheme.onSurfaceVariant,
                  fontWeight: FontWeight.bold,
                  fontSize: isSelected ? 11 : 10,
                ),
              );
            },
          ),
        ),
        titlesData: FlTitlesData(
          show: true,
          topTitles: const AxisTitles(
            sideTitles: SideTitles(showTitles: false),
          ),
          rightTitles: const AxisTitles(
            sideTitles: SideTitles(showTitles: false),
          ),
          leftTitles: const AxisTitles(
            sideTitles: SideTitles(showTitles: false),
          ),
          bottomTitles: AxisTitles(
            sideTitles: SideTitles(
              showTitles: true,
              reservedSize: 28,
              getTitlesWidget: (double value, TitleMeta meta) {
                final index = value.toInt();
                if (index >= 0 && index < trends.length) {
                  final isSelected = index == activeIndex;
                  return Padding(
                    padding: const EdgeInsets.only(top: 8.0),
                    child: Text(
                      trends[index].label,
                      style: TextStyle(
                        fontSize: 10,
                        fontWeight: isSelected
                            ? FontWeight.bold
                            : FontWeight.w500,
                        color: isSelected
                            ? primaryColor
                            : Theme.of(context).colorScheme.onSurfaceVariant,
                      ),
                    ),
                  );
                }
                return const SizedBox.shrink();
              },
            ),
          ),
        ),
        barGroups: trends.asMap().entries.map((entry) {
          final index = entry.key;
          final trend = entry.value;
          final isSelected = index == activeIndex;

          return BarChartGroupData(
            x: index,
            showingTooltipIndicators: trend.total > 0 ? [0] : [],
            barRods: [
              BarChartRodData(
                toY: trend.total,
                color: isSelected
                    ? primaryColor
                    : primaryColor.withValues(alpha: 0.55),
                width: 18,
                borderRadius: const BorderRadius.only(
                  topLeft: Radius.circular(6),
                  topRight: Radius.circular(6),
                ),
                backDrawRodData: BackgroundBarChartRodData(
                  show: true,
                  toY: maxY,
                  color: primaryColor.withValues(alpha: 0.05),
                ),
              ),
            ],
          );
        }).toList(),
      ),
    );
  }
}
