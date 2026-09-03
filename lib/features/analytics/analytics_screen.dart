import 'package:fl_chart/fl_chart.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:intl/intl.dart';
import 'package:go_router/go_router.dart';

import '../../models/category.dart';
import '../../models/date_range.dart';
import '../../models/health_score.dart';
import '../../providers/data_providers.dart';
import '../../theme/app_colors.dart';
import '../../widgets/app_card.dart';
import '../../widgets/category_badge.dart';
import '../../widgets/expense_row.dart';
import '../../widgets/formatters.dart';

enum _Period { week, month, year }

extension on _Period {
  String get label => switch (this) {
    _Period.week => 'Week',
    _Period.month => 'Month',
    _Period.year => 'Year',
  };

  /// The period containing [anchor]. Stepping the anchor backwards is how
  /// past months are reached — chosen over a free-form date picker because
  /// spending is compared period against period, and "vs last month" only
  /// means something between two calendar months.
  DateRange range(DateTime anchor) => switch (this) {
    _Period.week => DateRange.thisWeek(anchor),
    _Period.month => DateRange.thisMonth(anchor),
    _Period.year => DateRange.thisYear(anchor),
  };

  DateTime step(DateTime anchor, int by) => switch (this) {
    _Period.week => anchor.add(Duration(days: 7 * by)),
    // Day 1 avoids the 31st-of-the-month trap: DateTime(2026, 3, 31) minus a
    // month is not a date, and Dart would roll it into March.
    _Period.month => DateTime(anchor.year, anchor.month + by, 1),
    _Period.year => DateTime(anchor.year + by, anchor.month, 1),
  };

  /// What to call the period the anchor sits in.
  String title(DateTime anchor) {
    final now = DateTime.now();
    final current = range(now).start == range(anchor).start;
    return switch (this) {
      _Period.week => current
          ? 'This week'
          : '${DateFormat('d MMM').format(range(anchor).start)} – '
              '${DateFormat('d MMM').format(range(anchor).end)}',
      _Period.month =>
        current ? 'This month' : DateFormat('MMMM yyyy').format(anchor),
      _Period.year => current ? 'This year' : DateFormat('yyyy').format(anchor),
    };
  }
}

/// Plain-language explanation of what each [HealthScoreMetric.id] measures,
/// shown behind the info icon on its row since the per-metric `detail` text
/// only covers the current period's number, not what the score means.
const _metricExplanations = <String, String>{
  'budget':
      'How much of your monthly budget you\'ve used so far this period. '
      'Staying under budget scores higher; going over pulls the score down.',
  'balance':
      'How spread out your spending is across categories. Spending a lot '
      'in one category (e.g. mostly dining) scores lower than spending '
      'that\'s balanced across several.',
  'consistency':
      'How steady your day-to-day spending is. Frequent small, regular '
      'purchases score higher than spending that swings wildly from a few '
      'large purchases.',
  'momentum':
      'How your total spending this period compares to the previous '
      'period. Spending less than before scores higher; spending more '
      'scores lower.',
};

Color _tierColor(HealthScoreTier tier) => switch (tier) {
  HealthScoreTier.excellent => AppColors.success,
  HealthScoreTier.good => AppColors.primary,
  HealthScoreTier.fair => AppColors.warning,
  HealthScoreTier.needsAttention => AppColors.error,
};

/// Shades of [base] used for the subcategory-level donut, spread evenly
/// around its lightness so segments stay visually distinct while clearly
/// belonging to the same parent category.
Color _shade(Color base, int index, int count) {
  final hsl = HSLColor.fromColor(base);
  final spread = count <= 1 ? 0.0 : (index - (count - 1) / 2) * (0.5 / count);
  final lightness = (hsl.lightness + spread).clamp(0.28, 0.82);
  return hsl.withLightness(lightness).toColor();
}

class AnalyticsScreen extends ConsumerStatefulWidget {
  const AnalyticsScreen({super.key});

  @override
  ConsumerState<AnalyticsScreen> createState() => _AnalyticsScreenState();
}

class _AnalyticsScreenState extends ConsumerState<AnalyticsScreen> {
  _Period _period = _Period.month;

  /// Any day inside the period being viewed. Stepping this is what moves
  /// between months; it never goes past the current period, because there is
  /// no spending recorded in the future.
  DateTime _anchor = DateTime.now();
  Category? _drillCategory;
  String? _drillSubcategory;

  bool get _isCurrentPeriod =>
      _period.range(_anchor).start == _period.range(DateTime.now()).start;

  void _resetDrillDown() {
    _drillCategory = null;
    _drillSubcategory = null;
  }

  @override
  Widget build(BuildContext context) {
    final range = _period.range(_anchor);
    final healthAsync = ref.watch(healthScoreProvider(range));
    final byCategoryAsync = ref.watch(spendingByCategoryProvider(range));
    final bySubcategoryAsync = _drillCategory == null
        ? null
        : ref.watch(
            spendingBySubcategoryProvider((
              range: range,
              category: _drillCategory!,
            )),
          );
    final trendAsync = ref.watch(spendingTrendProvider(range));
    final insightAsync = ref.watch(insightProvider(range));
    final itemsAsync = ref.watch(
      expenseItemsProvider((
        range: range,
        cats: _drillCategory == null ? null : {_drillCategory!},
      )),
    );

    return Scaffold(
      appBar: AppBar(title: const Text('Analytics')),
      body: ListView(
        padding: const EdgeInsets.fromLTRB(16, 8, 16, 32),
        children: [
          SegmentedButton<_Period>(
            segments: [
              for (final p in _Period.values)
                ButtonSegment(value: p, label: Text(p.label)),
            ],
            selected: {_period},
            onSelectionChanged: (s) => setState(() {
              _period = s.first;
              // Switching granularity keeps you in "now" rather than
              // stranding you in, say, the 37th week of last year.
              _anchor = DateTime.now();
              _resetDrillDown();
            }),
          ),
          const SizedBox(height: 8),
          Row(
            children: [
              IconButton(
                icon: const Icon(Icons.chevron_left),
                tooltip: 'Previous',
                onPressed: () => setState(() {
                  _anchor = _period.step(_anchor, -1);
                  _resetDrillDown();
                }),
              ),
              Expanded(
                child: Text(
                  _period.title(_anchor),
                  textAlign: TextAlign.center,
                  style: const TextStyle(
                      fontWeight: FontWeight.w700, fontSize: 15),
                ),
              ),
              IconButton(
                icon: const Icon(Icons.chevron_right),
                tooltip: 'Next',
                // Disabled at the current period: there is nothing recorded
                // in the future, and an empty chart reads as a bug.
                onPressed: _isCurrentPeriod
                    ? null
                    : () => setState(() {
                          _anchor = _period.step(_anchor, 1);
                          _resetDrillDown();
                        }),
              ),
            ],
          ),
          const SizedBox(height: 20),
          healthAsync.when(
            loading: () => const Padding(
              padding: EdgeInsets.symmetric(vertical: 24),
              child: Center(child: CircularProgressIndicator()),
            ),
            error: (e, st) => Text('Error: $e'),
            data: (health) => _HealthScoreCard(health: health),
          ),
          const SizedBox(height: 20),
          if (_drillCategory == null)
            byCategoryAsync.when(
              loading: () => const Padding(
                padding: EdgeInsets.symmetric(vertical: 60),
                child: Center(child: CircularProgressIndicator()),
              ),
              error: (e, st) => Text('Error: $e'),
              data: (byCategory) {
                final total = byCategory.values.fold(0.0, (a, b) => a + b);
                final nonZero =
                    byCategory.entries.where((e) => e.value > 0).toList()
                      ..sort((a, b) => b.value.compareTo(a.value));

                if (nonZero.isEmpty) {
                  return const AppCard(
                    child: Padding(
                      padding: EdgeInsets.symmetric(vertical: 24),
                      child: Center(
                        child: Text(
                          'No spending in this period.',
                          style: TextStyle(color: AppColors.textSecondary),
                        ),
                      ),
                    ),
                  );
                }

                return AppCard(
                  child: Column(
                    children: [
                      SizedBox(
                        height: 220,
                        child: Stack(
                          alignment: Alignment.center,
                          children: [
                            PieChart(
                              PieChartData(
                                sectionsSpace: 2,
                                centerSpaceRadius: 62,
                                sections: [
                                  for (final e in nonZero)
                                    PieChartSectionData(
                                      value: e.value,
                                      color: e.key.color,
                                      radius: 46,
                                      showTitle: false,
                                    ),
                                ],
                                pieTouchData: PieTouchData(
                                  touchCallback: (event, response) {
                                    // Only a completed tap navigates.
                                    //
                                    // isInterestedForInteractions is true for
                                    // pan/drag events as well, so using it
                                    // here meant the drill-down fired the
                                    // instant a finger landed on the chart —
                                    // scrolling the page over the donut threw
                                    // you into whichever slice you happened
                                    // to touch. FlTapUpEvent only arrives
                                    // when the finger goes down and lifts
                                    // without dragging.
                                    if (event is! FlTapUpEvent ||
                                        response?.touchedSection == null) {
                                      return;
                                    }
                                    final idx = response!
                                        .touchedSection!
                                        .touchedSectionIndex;
                                    if (idx < 0 || idx >= nonZero.length) {
                                      return;
                                    }
                                    setState(
                                      () => _drillCategory = nonZero[idx].key,
                                    );
                                  },
                                ),
                              ),
                            ),
                            Column(
                              mainAxisSize: MainAxisSize.min,
                              children: [
                                const Text(
                                  'Total',
                                  style: TextStyle(
                                    color: AppColors.textSecondary,
                                    fontSize: 12,
                                  ),
                                ),
                                Text(
                                  Formatters.currency(total),
                                  style: const TextStyle(
                                    fontWeight: FontWeight.w800,
                                    fontSize: 18,
                                  ),
                                ),
                              ],
                            ),
                          ],
                        ),
                      ),
                      const SizedBox(height: 4),
                      const Text(
                        'Tap a category to see its breakdown',
                        style: TextStyle(
                          color: AppColors.textSecondary,
                          fontSize: 11.5,
                        ),
                      ),
                      const SizedBox(height: 10),
                      Wrap(
                        spacing: 8,
                        runSpacing: 8,
                        alignment: WrapAlignment.center,
                        children: [
                          for (final e in nonZero)
                            GestureDetector(
                              onTap: () =>
                                  setState(() => _drillCategory = e.key),
                              child: CategoryBadge(e.key, dense: true),
                            ),
                        ],
                      ),
                    ],
                  ),
                );
              },
            )
          else
            (bySubcategoryAsync ?? const AsyncValue.loading()).when(
              loading: () => const Padding(
                padding: EdgeInsets.symmetric(vertical: 60),
                child: Center(child: CircularProgressIndicator()),
              ),
              error: (e, st) => Text('Error: $e'),
              data: (bySubcategory) {
                final category = _drillCategory!;
                final total = bySubcategory.values.fold(0.0, (a, b) => a + b);
                final nonZero =
                    bySubcategory.entries.where((e) => e.value > 0).toList()
                      ..sort((a, b) => b.value.compareTo(a.value));

                return AppCard(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      InkWell(
                        onTap: () => setState(() => _resetDrillDown()),
                        borderRadius: BorderRadius.circular(8),
                        child: const Padding(
                          padding: EdgeInsets.symmetric(vertical: 4),
                          child: Row(
                            children: [
                              Icon(
                                Icons.arrow_back,
                                size: 16,
                                color: AppColors.primary,
                              ),
                              SizedBox(width: 4),
                              Text(
                                'All categories',
                                style: TextStyle(
                                  color: AppColors.primary,
                                  fontWeight: FontWeight.w600,
                                ),
                              ),
                            ],
                          ),
                        ),
                      ),
                      const SizedBox(height: 8),
                      Row(
                        children: [
                          CategoryIcon(category, size: 32),
                          const SizedBox(width: 10),
                          Text(
                            category.label,
                            style: const TextStyle(
                              fontWeight: FontWeight.w700,
                              fontSize: 16,
                            ),
                          ),
                        ],
                      ),
                      const SizedBox(height: 8),
                      if (nonZero.isEmpty)
                        const Padding(
                          padding: EdgeInsets.symmetric(vertical: 24),
                          child: Center(
                            child: Text(
                              'No spending in this category for this period.',
                              style: TextStyle(color: AppColors.textSecondary),
                            ),
                          ),
                        )
                      else ...[
                        SizedBox(
                          height: 220,
                          child: Stack(
                            alignment: Alignment.center,
                            children: [
                              PieChart(
                                PieChartData(
                                  sectionsSpace: 2,
                                  centerSpaceRadius: 62,
                                  sections: [
                                    for (var i = 0; i < nonZero.length; i++)
                                      PieChartSectionData(
                                        value: nonZero[i].value,
                                        color: _shade(
                                          category.color,
                                          i,
                                          nonZero.length,
                                        ),
                                        radius: 46,
                                        showTitle: false,
                                      ),
                                  ],
                                  pieTouchData: PieTouchData(
                                    touchCallback: (event, response) {
                                      // Tap-only; see the note on the
                                      // category donut above.
                                      if (event is! FlTapUpEvent ||
                                          response?.touchedSection == null) {
                                        return;
                                      }
                                      final idx = response!
                                          .touchedSection!
                                          .touchedSectionIndex;
                                      if (idx < 0 || idx >= nonZero.length) {
                                        return;
                                      }
                                      setState(() {
                                        final tapped = nonZero[idx].key;
                                        _drillSubcategory =
                                            _drillSubcategory == tapped
                                            ? null
                                            : tapped;
                                      });
                                    },
                                  ),
                                ),
                              ),
                              Column(
                                mainAxisSize: MainAxisSize.min,
                                children: [
                                  Text(
                                    category.label,
                                    textAlign: TextAlign.center,
                                    style: const TextStyle(
                                      color: AppColors.textSecondary,
                                      fontSize: 11,
                                    ),
                                  ),
                                  Text(
                                    Formatters.currency(total),
                                    style: const TextStyle(
                                      fontWeight: FontWeight.w800,
                                      fontSize: 18,
                                    ),
                                  ),
                                ],
                              ),
                            ],
                          ),
                        ),
                        const SizedBox(height: 4),
                        const Text(
                          'Tap a slice to filter the list below',
                          style: TextStyle(
                            color: AppColors.textSecondary,
                            fontSize: 11.5,
                          ),
                        ),
                        const SizedBox(height: 10),
                        Wrap(
                          spacing: 8,
                          runSpacing: 8,
                          alignment: WrapAlignment.center,
                          children: [
                            for (var i = 0; i < nonZero.length; i++)
                              GestureDetector(
                                onTap: () => setState(() {
                                  final tapped = nonZero[i].key;
                                  _drillSubcategory =
                                      _drillSubcategory == tapped
                                      ? null
                                      : tapped;
                                }),
                                child: Opacity(
                                  opacity:
                                      _drillSubcategory == null ||
                                          _drillSubcategory == nonZero[i].key
                                      ? 1
                                      : 0.4,
                                  child: Container(
                                    padding: const EdgeInsets.symmetric(
                                      horizontal: 10,
                                      vertical: 6,
                                    ),
                                    decoration: BoxDecoration(
                                      color: _shade(
                                        category.color,
                                        i,
                                        nonZero.length,
                                      ).withValues(alpha: 0.14),
                                      borderRadius: BorderRadius.circular(20),
                                    ),
                                    child: Text(
                                      nonZero[i].key,
                                      style: TextStyle(
                                        color: _shade(
                                          category.color,
                                          i,
                                          nonZero.length,
                                        ),
                                        fontWeight: FontWeight.w600,
                                        fontSize: 12,
                                      ),
                                    ),
                                  ),
                                ),
                              ),
                          ],
                        ),
                      ],
                    ],
                  ),
                );
              },
            ),
          const SizedBox(height: 20),
          const Text(
            'Spending Trend',
            style: TextStyle(fontWeight: FontWeight.w700, fontSize: 15),
          ),
          const SizedBox(height: 8),
          trendAsync.when(
            loading: () => const SizedBox(height: 160),
            error: (e, st) => Text('Error: $e'),
            data: (trend) {
              if (trend.isEmpty) return const SizedBox.shrink();
              final maxY = trend
                  .map((d) => d.amount)
                  .fold(0.0, (a, b) => a > b ? a : b);
              return AppCard(
                child: SizedBox(
                  height: 160,
                  child: LineChart(
                    LineChartData(
                      minY: 0,
                      maxY: maxY <= 0 ? 100 : maxY * 1.2,
                      gridData: const FlGridData(show: false),
                      titlesData: const FlTitlesData(
                        topTitles: AxisTitles(
                          sideTitles: SideTitles(showTitles: false),
                        ),
                        rightTitles: AxisTitles(
                          sideTitles: SideTitles(showTitles: false),
                        ),
                        leftTitles: AxisTitles(
                          sideTitles: SideTitles(showTitles: false),
                        ),
                        bottomTitles: AxisTitles(
                          sideTitles: SideTitles(showTitles: false),
                        ),
                      ),
                      borderData: FlBorderData(show: false),
                      lineTouchData: LineTouchData(
                        touchTooltipData: LineTouchTooltipData(
                          getTooltipColor: (_) => AppColors.textPrimary,
                          tooltipRoundedRadius: 8,
                          getTooltipItems: (touchedSpots) => [
                            for (final spot in touchedSpots)
                              LineTooltipItem(
                                Formatters.currency(spot.y),
                                const TextStyle(
                                  color: Colors.white,
                                  fontWeight: FontWeight.w700,
                                  fontSize: 13,
                                ),
                              ),
                          ],
                        ),
                        getTouchedSpotIndicator: (barData, indexes) => [
                          for (final _ in indexes)
                            TouchedSpotIndicatorData(
                              const FlLine(
                                color: AppColors.primaryDark,
                                strokeWidth: 2,
                              ),
                              FlDotData(
                                getDotPainter: (spot, percent, bar, index) =>
                                    FlDotCirclePainter(
                                      radius: 4,
                                      color: AppColors.primary,
                                      strokeWidth: 2,
                                      strokeColor: Colors.white,
                                    ),
                              ),
                            ),
                        ],
                      ),
                      lineBarsData: [
                        LineChartBarData(
                          spots: [
                            for (var i = 0; i < trend.length; i++)
                              FlSpot(i.toDouble(), trend[i].amount),
                          ],
                          isCurved: true,
                          color: AppColors.primary,
                          barWidth: 3,
                          dotData: const FlDotData(show: false),
                          belowBarData: BarAreaData(
                            show: true,
                            color: AppColors.primary.withValues(alpha: 0.12),
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
              );
            },
          ),
          const SizedBox(height: 20),
          insightAsync.when(
            loading: () => const SizedBox.shrink(),
            error: (e, st) => const SizedBox.shrink(),
            data: (insight) => Container(
              padding: const EdgeInsets.all(18),
              decoration: BoxDecoration(
                gradient: const LinearGradient(
                  colors: [Color(0xFF6C5CE7), AppColors.primary],
                  begin: Alignment.topLeft,
                  end: Alignment.bottomRight,
                ),
                borderRadius: BorderRadius.circular(18),
              ),
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  const Icon(Icons.auto_awesome, color: Colors.white, size: 22),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        const Text(
                          'MyCents Insight',
                          style: TextStyle(
                            color: Colors.white,
                            fontWeight: FontWeight.w700,
                            fontSize: 13,
                          ),
                        ),
                        const SizedBox(height: 6),
                        Text(
                          insight.text,
                          style: const TextStyle(
                            color: Colors.white,
                            fontSize: 13.5,
                            height: 1.4,
                          ),
                        ),
                      ],
                    ),
                  ),
                ],
              ),
            ),
          ),
          if (_drillCategory != null) ...[
            const SizedBox(height: 20),
            Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                Text(
                  _drillSubcategory == null
                      ? '${_drillCategory!.label} transactions'
                      : '${_drillCategory!.label} · $_drillSubcategory',
                  style: const TextStyle(
                    fontWeight: FontWeight.w700,
                    fontSize: 15,
                  ),
                ),
                TextButton(
                  onPressed: () => setState(() => _resetDrillDown()),
                  child: const Text('Clear'),
                ),
              ],
            ),
            itemsAsync.when(
              loading: () => const Padding(
                padding: EdgeInsets.symmetric(vertical: 24),
                child: Center(child: CircularProgressIndicator()),
              ),
              error: (e, st) => Text('Error: $e'),
              data: (allItems) {
                final items = _drillSubcategory == null
                    ? allItems
                    : allItems
                          .where((i) => i.subCategory == _drillSubcategory)
                          .toList();
                if (items.isEmpty) {
                  return const Padding(
                    padding: EdgeInsets.symmetric(vertical: 24),
                    child: Center(
                      child: Text(
                        'No transactions match.',
                        style: TextStyle(color: AppColors.textSecondary),
                      ),
                    ),
                  );
                }
                return AppCard(
                  padding: const EdgeInsets.symmetric(horizontal: 8),
                  child: Column(
                    children: [
                      for (final item in items) ...[
                        ExpenseRow(
                          item: item,
                          // Same editor for every expense; the receipt
                          // behind a scanned one is linked from inside it.
                          onTap: () =>
                              context.push('/manual-entry', extra: item),
                        ),
                        if (item != items.last) const Divider(height: 1),
                      ],
                    ],
                  ),
                );
              },
            ),
          ],
        ],
      ),
    );
  }
}

class _HealthScoreCard extends StatelessWidget {
  const _HealthScoreCard({required this.health});

  final FinancialHealthScore health;

  @override
  Widget build(BuildContext context) {
    final tier = health.overall.tier;
    final color = _tierColor(tier);

    return AppCard(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Container(
                width: 60,
                height: 60,
                decoration: BoxDecoration(
                  shape: BoxShape.circle,
                  color: color.withValues(alpha: 0.12),
                  border: Border.all(color: color, width: 3),
                ),
                alignment: Alignment.center,
                child: Text(
                  health.overall.round().toString(),
                  style: TextStyle(
                    fontWeight: FontWeight.w800,
                    fontSize: 19,
                    color: color,
                  ),
                ),
              ),
              const SizedBox(width: 14),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    const Text(
                      'Financial Health',
                      style: TextStyle(
                        fontWeight: FontWeight.w700,
                        fontSize: 15,
                      ),
                    ),
                    const SizedBox(height: 2),
                    Text(
                      tier.label,
                      style: TextStyle(
                        color: color,
                        fontWeight: FontWeight.w700,
                        fontSize: 13,
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),
          const SizedBox(height: 18),
          for (final metric in health.metrics) ...[
            _MetricRow(metric: metric),
            if (metric != health.metrics.last) const SizedBox(height: 12),
          ],
        ],
      ),
    );
  }
}

class _MetricRow extends StatelessWidget {
  const _MetricRow({required this.metric});

  final HealthScoreMetric metric;

  @override
  Widget build(BuildContext context) {
    final color = _tierColor(metric.score.tier);
    final explanation = _metricExplanations[metric.id];
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          mainAxisAlignment: MainAxisAlignment.spaceBetween,
          children: [
            Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                Text(
                  metric.label,
                  style: const TextStyle(
                    fontWeight: FontWeight.w600,
                    fontSize: 13,
                  ),
                ),
                if (explanation != null) ...[
                  const SizedBox(width: 4),
                  Tooltip(
                    message: explanation,
                    triggerMode: TooltipTriggerMode.tap,
                    margin: const EdgeInsets.symmetric(horizontal: 24),
                    padding: const EdgeInsets.all(10),
                    textStyle: const TextStyle(
                      color: Colors.white,
                      fontSize: 12,
                      height: 1.35,
                    ),
                    decoration: BoxDecoration(
                      color: AppColors.textPrimary,
                      borderRadius: BorderRadius.circular(8),
                    ),
                    child: const Icon(
                      Icons.info_outline,
                      size: 14,
                      color: AppColors.textSecondary,
                    ),
                  ),
                ],
              ],
            ),
            Text(
              metric.score.round().toString(),
              style: TextStyle(
                fontWeight: FontWeight.w700,
                fontSize: 13,
                color: color,
              ),
            ),
          ],
        ),
        const SizedBox(height: 5),
        ClipRRect(
          borderRadius: BorderRadius.circular(6),
          child: LinearProgressIndicator(
            value: (metric.score / 100).clamp(0, 1),
            minHeight: 6,
            backgroundColor: AppColors.divider,
            valueColor: AlwaysStoppedAnimation(color),
          ),
        ),
        const SizedBox(height: 5),
        Text(
          metric.detail,
          style: const TextStyle(
            color: AppColors.textSecondary,
            fontSize: 11.5,
          ),
        ),
      ],
    );
  }
}
