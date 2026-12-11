import 'package:fl_chart/fl_chart.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../../../core/utils/locale_provider.dart';
import '../data/dashboard_providers.dart';
import 'widgets/trend_bar_chart.dart';

class DashboardScreen extends ConsumerStatefulWidget {
  const DashboardScreen({super.key});

  @override
  ConsumerState<DashboardScreen> createState() => _DashboardScreenState();
}

class _DashboardScreenState extends ConsumerState<DashboardScreen> {
  int? _touchedPieIndex;

  static const List<Color> _categoryPalette = [
    Color(0xFF1E88E5),
    Color(0xFFE53935),
    Color(0xFF43A047),
    Color(0xFFFB8C00),
    Color(0xFF8E24AA),
    Color(0xFF00897B),
    Color(0xFFD81B60),
    Color(0xFF3949AB),
    Color(0xFF6D4C41),
    Color(0xFF00ACC1),
  ];

  String _filterLabel(WidgetRef ref, String filter, {required bool isBarMode}) {
    if (isBarMode) {
      if (filter == 'This Week') return ref.watch(trProvider('chart_days'));
      if (filter == 'This Month') return ref.watch(trProvider('chart_weeks'));
      if (filter == 'Last 3 Months') {
        return ref.watch(trProvider('chart_months'));
      }
      if (filter == 'All Time') return ref.watch(trProvider('chart_years'));
    }
    if (filter == 'This Week') return ref.watch(trProvider('this_week'));
    if (filter == 'This Month') return ref.watch(trProvider('this_month'));
    if (filter == 'Last 3 Months') {
      return ref.watch(trProvider('last_3_months'));
    }
    if (filter == 'All Time') return ref.watch(trProvider('all_time'));
    return filter;
  }

  @override
  Widget build(BuildContext context) {
    final chartType = ref.watch(chartTypeProvider);
    final activeFilter = ref.watch(timeFilterProvider);
    final periodOffset = ref.watch(periodOffsetProvider);
    final customWindow = ref.watch(customInspectWindowProvider);
    final activeWindow = ref.watch(activePeriodWindowProvider);

    final isPieSelected = chartType == 'Pie';
    final isBarSelected = !isPieSelected;
    final currentDisplayFilter = _filterLabel(
      ref,
      activeFilter,
      isBarMode: isBarSelected,
    );

    return Padding(
      padding: const EdgeInsets.all(16.0),
      child: Column(
        children: [
          // 1. Toggle + Granularity Row
          Row(
            children: [
              Expanded(
                child: SegmentedButton<String>(
                  segments: [
                    ButtonSegment(
                      value: 'Pie',
                      icon: const Icon(Icons.pie_chart_outline),
                      label: Text(ref.watch(trProvider('breakdown'))),
                    ),
                    ButtonSegment(
                      value: 'Bar',
                      icon: const Icon(Icons.bar_chart_outlined),
                      label: Text(ref.watch(trProvider('trends'))),
                    ),
                  ],
                  selected: {chartType},
                  onSelectionChanged: (value) {
                    ref.read(chartTypeProvider.notifier).state = value.first;
                    if (value.first == 'Bar') {
                      ref.read(customInspectWindowProvider.notifier).state =
                          null;
                    }
                  },
                ),
              ),
              const SizedBox(width: 8),
              PopupMenuButton<String>(
                initialValue: activeFilter,
                onSelected: (String filter) {
                  ref.read(timeFilterProvider.notifier).state = filter;
                  ref.read(periodOffsetProvider.notifier).state = 0;
                  ref.read(customInspectWindowProvider.notifier).state = null;
                  setState(() => _touchedPieIndex = null);
                },
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(16),
                ),
                itemBuilder: (BuildContext context) {
                  return [
                    'This Week',
                    'This Month',
                    'Last 3 Months',
                    'All Time',
                  ].map((String filter) {
                    final displayFilter = _filterLabel(
                      ref,
                      filter,
                      isBarMode: isBarSelected,
                    );
                    return PopupMenuItem<String>(
                      value: filter,
                      child: Text(
                        displayFilter,
                        style: TextStyle(
                          fontWeight: activeFilter == filter
                              ? FontWeight.bold
                              : FontWeight.normal,
                          color: activeFilter == filter
                              ? Theme.of(context).colorScheme.primary
                              : null,
                        ),
                      ),
                    );
                  }).toList();
                },
                child: Container(
                  constraints: const BoxConstraints(minHeight: 44),
                  padding: const EdgeInsets.symmetric(
                    horizontal: 12,
                    vertical: 8,
                  ),
                  decoration: BoxDecoration(
                    color: Theme.of(context).colorScheme.surfaceContainerHighest
                        .withValues(alpha: 0.6),
                    borderRadius: BorderRadius.circular(20),
                  ),
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Text(
                        currentDisplayFilter,
                        style: TextStyle(
                          fontWeight: FontWeight.bold,
                          fontSize: 13,
                          color: Theme.of(context).colorScheme.onSurfaceVariant,
                        ),
                      ),
                      const SizedBox(width: 2),
                      Icon(
                        Icons.arrow_drop_down,
                        color: Theme.of(context).colorScheme.onSurfaceVariant,
                      ),
                    ],
                  ),
                ),
              ),
            ],
          ),

          // 2. Period Stepper (visible in Breakdown mode when a bounded cycle or inspected bar is active)
          if (isPieSelected &&
              (activeFilter != 'All Time' || customWindow != null)) ...[
            const SizedBox(height: 10),
            Row(
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                if (customWindow == null)
                  IconButton(
                    icon: const Icon(Icons.chevron_left),
                    onPressed: () {
                      ref.read(periodOffsetProvider.notifier).state =
                          periodOffset - 1;
                      setState(() => _touchedPieIndex = null);
                    },
                  ),
                Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 14,
                    vertical: 6,
                  ),
                  decoration: BoxDecoration(
                    color: Theme.of(
                      context,
                    ).colorScheme.primaryContainer.withValues(alpha: 0.45),
                    borderRadius: BorderRadius.circular(16),
                  ),
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Text(
                        activeWindow.label,
                        style: TextStyle(
                          fontWeight: FontWeight.bold,
                          fontSize: 13,
                          color: Theme.of(context).colorScheme.primary,
                        ),
                      ),
                      if (customWindow != null) ...[
                        const SizedBox(width: 6),
                        InkWell(
                          onTap: () {
                            ref
                                    .read(customInspectWindowProvider.notifier)
                                    .state =
                                null;
                          },
                          child: Icon(
                            Icons.close,
                            size: 16,
                            color: Theme.of(context).colorScheme.primary,
                          ),
                        ),
                      ],
                    ],
                  ),
                ),
                if (customWindow == null)
                  IconButton(
                    icon: const Icon(Icons.chevron_right),
                    onPressed: periodOffset < 0
                        ? () {
                            ref.read(periodOffsetProvider.notifier).state =
                                periodOffset + 1;
                            setState(() => _touchedPieIndex = null);
                          }
                        : null,
                  ),
              ],
            ),
          ],

          const SizedBox(height: 12),

          // 3. GRAPH AREA
          Expanded(
            child: isPieSelected
                ? _buildPieChartWindow(context)
                : const TrendBarChart(),
          ),
        ],
      ),
    );
  }

  Widget _buildPieChartWindow(BuildContext context) {
    final categoryTotals = ref.watch(categoryTotalsProvider);

    return categoryTotals.when(
      loading: () => const Center(child: CircularProgressIndicator()),
      error: (error, stack) =>
          Center(child: Text('${ref.watch(trProvider('error_prefix'))}$error')),
      data: (totals) {
        if (totals.isEmpty) {
          return Center(
            child: Text(
              ref.watch(trProvider('no_data_yet')),
              style: TextStyle(
                color: Theme.of(context).colorScheme.onSurfaceVariant,
              ),
            ),
          );
        }

        final grandTotal = totals.fold(0.0, (sum, item) => sum + item.total);

        return Column(
          children: [
            Text(
              '${grandTotal.toStringAsFixed(2)} ETB',
              style: const TextStyle(fontSize: 30, fontWeight: FontWeight.bold),
            ),
            Text(
              ref.watch(trProvider('total_spent')),
              style: TextStyle(
                color: Theme.of(context).colorScheme.onSurfaceVariant,
              ),
            ),
            const SizedBox(height: 16),

            SizedBox(
              height: 185,
              child: PieChart(
                PieChartData(
                  sectionsSpace: 2,
                  centerSpaceRadius: 42,
                  pieTouchData: PieTouchData(
                    touchCallback: (event, response) {
                      if (event is FlTapUpEvent) {
                        setState(() {
                          final idx =
                              response?.touchedSection?.touchedSectionIndex;
                          _touchedPieIndex = (_touchedPieIndex == idx)
                              ? null
                              : idx;
                        });
                      }
                    },
                  ),
                  sections: totals.asMap().entries.map((entry) {
                    final index = entry.key;
                    final item = entry.value;
                    final isTouched = index == _touchedPieIndex;
                    final percentage = grandTotal > 0
                        ? (item.total / grandTotal) * 100
                        : 0.0;
                    final color =
                        _categoryPalette[index % _categoryPalette.length];

                    return PieChartSectionData(
                      color: color,
                      value: item.total,
                      title: percentage >= 6
                          ? '${percentage.toStringAsFixed(0)}%'
                          : '',
                      radius: isTouched ? 58 : 48,
                      titleStyle: const TextStyle(
                        fontSize: 12,
                        fontWeight: FontWeight.bold,
                        color: Colors.white,
                      ),
                    );
                  }).toList(),
                ),
              ),
            ),
            const SizedBox(height: 12),

            Expanded(
              child: ListView.builder(
                itemCount: totals.length,
                itemBuilder: (context, index) {
                  final item = totals[index];
                  final color =
                      _categoryPalette[index % _categoryPalette.length];
                  final pct = grandTotal > 0
                      ? (item.total / grandTotal) * 100
                      : 0.0;

                  return Theme(
                    data: Theme.of(
                      context,
                    ).copyWith(dividerColor: Colors.transparent),
                    child: ExpansionTile(
                      tilePadding: const EdgeInsets.symmetric(horizontal: 12.0),
                      leading: CircleAvatar(backgroundColor: color, radius: 7),
                      title: Text(
                        item.category,
                        style: const TextStyle(fontWeight: FontWeight.w600),
                      ),
                      subtitle: Text(
                        '${pct.toStringAsFixed(1)}%',
                        style: TextStyle(
                          fontSize: 12,
                          color: Theme.of(context).colorScheme.onSurfaceVariant,
                        ),
                      ),
                      trailing: Text(
                        '${item.total.toStringAsFixed(2)} ETB',
                        style: const TextStyle(fontWeight: FontWeight.bold),
                      ),
                      children: [
                        Consumer(
                          builder: (context, ref, child) {
                            final expensesAsync = ref.watch(
                              categoryExpensesProvider(item.category),
                            );

                            return expensesAsync.when(
                              loading: () => const Padding(
                                padding: EdgeInsets.all(8.0),
                                child: SizedBox(
                                  height: 20,
                                  width: 20,
                                  child: CircularProgressIndicator(
                                    strokeWidth: 2,
                                  ),
                                ),
                              ),
                              error: (e, st) => Text(
                                '${ref.watch(trProvider('error_prefix'))}$e',
                              ),
                              data: (expenses) {
                                if (expenses.isEmpty) {
                                  return const SizedBox.shrink();
                                }

                                return Padding(
                                  padding: const EdgeInsets.only(bottom: 8.0),
                                  child: Column(
                                    children: expenses.map((expense) {
                                      final note = expense.rawNote.isEmpty
                                          ? ref.watch(
                                              trProvider('manual_entry'),
                                            )
                                          : expense.rawNote;
                                      return Padding(
                                        padding: const EdgeInsets.symmetric(
                                          horizontal: 28.0,
                                          vertical: 4.0,
                                        ),
                                        child: Row(
                                          mainAxisAlignment:
                                              MainAxisAlignment.spaceBetween,
                                          children: [
                                            Expanded(
                                              child: Text(
                                                note,
                                                style: TextStyle(
                                                  fontSize: 13,
                                                  color: Theme.of(context)
                                                      .colorScheme
                                                      .onSurfaceVariant,
                                                ),
                                                overflow: TextOverflow.ellipsis,
                                              ),
                                            ),
                                            Text(
                                              '${expense.amount.toStringAsFixed(2)} ETB',
                                              style: TextStyle(
                                                fontSize: 13,
                                                fontWeight: FontWeight.w500,
                                                color: Theme.of(
                                                  context,
                                                ).colorScheme.primary,
                                              ),
                                            ),
                                          ],
                                        ),
                                      );
                                    }).toList(),
                                  ),
                                );
                              },
                            );
                          },
                        ),
                      ],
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
}
