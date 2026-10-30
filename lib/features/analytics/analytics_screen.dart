import 'dart:math' as math;

import 'package:fl_chart/fl_chart.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:intl/intl.dart';
import 'package:go_router/go_router.dart';

import '../../models/category.dart';
import '../../models/date_range.dart';
import '../../models/health_score.dart';
import '../../providers/data_providers.dart';
import '../../theme/app_palette.dart';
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
      'How much of your budget you\'ve used this period: your monthly '
      'budget for a month, twelve times it for a year. Weeks are not scored '
      'against a budget. Staying under scores higher; going over pulls the '
      'score down.',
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

Color _tierColor(BuildContext context, HealthScoreTier tier) => switch (tier) {
  HealthScoreTier.excellent => context.palette.success,
  HealthScoreTier.good => context.palette.primary,
  HealthScoreTier.fair => context.palette.warning,
  HealthScoreTier.needsAttention => context.palette.error,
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
      expenseItemsProvider(
        ExpenseQuery(
          range: range,
          cats: _drillCategory == null ? null : {_drillCategory!},
        ),
      ),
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
                  return AppCard(
                    child: Padding(
                      padding: const EdgeInsets.symmetric(vertical: 24),
                      child: Center(
                        child: Text(
                          'No spending in this period.',
                          style: TextStyle(color: context.palette.textSecondary),
                        ),
                      ),
                    ),
                  );
                }

                return AppCard(
                  child: Column(
                    children: [
                      SizedBox(
                        height: _donutHeight,
                        child: Stack(
                          alignment: Alignment.center,
                          children: [
                            PieChart(
                              PieChartData(
                                sectionsSpace: 2,
                                centerSpaceRadius: _donutCenterRadius,
                                sections: _donutSections(
                                  context,
                                  [
                                    for (final e in nonZero)
                                      _Slice(
                                        label: e.key.label,
                                        value: e.value,
                                        color: e.key.colorIn(context),
                                      ),
                                  ],
                                  total,
                                ),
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
                                Text(
                                  'Total',
                                  style: TextStyle(
                                    color: context.palette.textSecondary,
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
                      Text(
                        'Tap a category to see its breakdown',
                        style: TextStyle(
                          color: context.palette.textSecondary,
                          fontSize: 11.5,
                        ),
                      ),
                      const SizedBox(height: 10),
                      for (final e in nonZero)
                        _LegendRow(
                          slice: _Slice(
                            label: e.key.label,
                            value: e.value,
                            color: e.key.colorIn(context),
                          ),
                          total: total,
                          leading: CategoryIcon(e.key, size: 26),
                          onTap: () =>
                              setState(() => _drillCategory = e.key),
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
                        child: Padding(
                          padding: const EdgeInsets.symmetric(vertical: 4),
                          child: Row(
                            children: [
                              Icon(
                                Icons.arrow_back,
                                size: 16,
                                color: context.palette.primary,
                              ),
                              const SizedBox(width: 4),
                              Text(
                                'All categories',
                                style: TextStyle(
                                  color: context.palette.primary,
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
                        Padding(
                          padding: const EdgeInsets.symmetric(vertical: 24),
                          child: Center(
                            child: Text(
                              'No spending in this category for this period.',
                              style: TextStyle(color: context.palette.textSecondary),
                            ),
                          ),
                        )
                      else ...[
                        SizedBox(
                          height: _donutHeight,
                          child: Stack(
                            alignment: Alignment.center,
                            children: [
                              PieChart(
                                PieChartData(
                                  sectionsSpace: 2,
                                  centerSpaceRadius: _donutCenterRadius,
                                  sections: _donutSections(
                                    context,
                                    [
                                      for (var i = 0; i < nonZero.length; i++)
                                        _Slice(
                                          label: nonZero[i].key,
                                          value: nonZero[i].value,
                                          color: _shade(
                                            category.colorIn(context),
                                            i,
                                            nonZero.length,
                                          ),
                                        ),
                                    ],
                                    total,
                                    // Filtering the list below dims the
                                    // slices it excludes, so the chart and
                                    // the list always agree.
                                    dimmedExcept: _drillSubcategory,
                                  ),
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
                                    style: TextStyle(
                                      color: context.palette.textSecondary,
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
                        Text(
                          'Tap a slice to filter the list below',
                          style: TextStyle(
                            color: context.palette.textSecondary,
                            fontSize: 11.5,
                          ),
                        ),
                        const SizedBox(height: 10),
                        for (var i = 0; i < nonZero.length; i++)
                          _LegendRow(
                            slice: _Slice(
                              label: nonZero[i].key,
                              value: nonZero[i].value,
                              color: _shade(
                                category.colorIn(context),
                                i,
                                nonZero.length,
                              ),
                            ),
                            total: total,
                            dimmed: _drillSubcategory != null &&
                                _drillSubcategory != nonZero[i].key,
                            onTap: () => setState(() {
                              final tapped = nonZero[i].key;
                              _drillSubcategory =
                                  _drillSubcategory == tapped ? null : tapped;
                            }),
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
              final peak = trend
                  .map((d) => d.amount)
                  .fold(0.0, (a, b) => a > b ? a : b);
              // Round the top of the axis up to a whole step, so the highest
              // gridline is a round number and the peak is not clipped.
              final step = _niceStep(peak);
              final maxY = peak <= 0 ? step * 4 : (peak / step).ceil() * step;
              final labelStyle = TextStyle(
                color: context.palette.textSecondary,
                fontSize: 10,
              );
              final axisNameStyle = TextStyle(
                color: context.palette.textSecondary,
                fontSize: 11,
                fontWeight: FontWeight.w600,
              );
              // One label per this many days, so a year does not try to
              // print 365 of them on top of each other.
              final labelEvery = (trend.length / 5).ceil().clamp(1, 999);
              final dateFormat = switch (_period) {
                _Period.week => DateFormat('E'),
                _Period.month => DateFormat('d MMM'),
                _Period.year => DateFormat('MMM'),
              };
              return AppCard(
                child: SizedBox(
                  height: 210,
                  child: LineChart(
                    LineChartData(
                      minY: 0,
                      maxY: maxY,
                      // Horizontal lines only, on the same step as the left
                      // labels — they are what makes a value readable off
                      // the axis rather than guessed.
                      gridData: FlGridData(
                        show: true,
                        drawVerticalLine: false,
                        horizontalInterval: step,
                        getDrawingHorizontalLine: (_) => FlLine(
                          color: context.palette.divider,
                          strokeWidth: 1,
                        ),
                      ),
                      titlesData: FlTitlesData(
                        topTitles: const AxisTitles(
                          sideTitles: SideTitles(showTitles: false),
                        ),
                        rightTitles: const AxisTitles(
                          sideTitles: SideTitles(showTitles: false),
                        ),
                        leftTitles: AxisTitles(
                          axisNameSize: 22,
                          axisNameWidget: Padding(
                            padding: const EdgeInsets.only(bottom: 6),
                            child: Text('Spending (THB)', style: axisNameStyle),
                          ),
                          sideTitles: SideTitles(
                            showTitles: true,
                            interval: step,
                            reservedSize: 46,
                            getTitlesWidget: (value, meta) {
                              // The top of the axis carries the axis name;
                              // repeating the value there reads as clutter.
                              if (value >= maxY) return const SizedBox.shrink();
                              return Padding(
                                padding: const EdgeInsets.only(right: 6),
                                child: Text(
                                  _compactBaht(value),
                                  style: labelStyle,
                                  textAlign: TextAlign.right,
                                ),
                              );
                            },
                          ),
                        ),
                        bottomTitles: AxisTitles(
                          axisNameSize: 20,
                          axisNameWidget: Text(
                            _period == _Period.year ? 'Month' : 'Date',
                            style: axisNameStyle,
                          ),
                          sideTitles: SideTitles(
                            showTitles: true,
                            interval: 1,
                            reservedSize: 26,
                            getTitlesWidget: (value, meta) {
                              final i = value.round();
                              if (i < 0 || i >= trend.length) {
                                return const SizedBox.shrink();
                              }
                              if (i % labelEvery != 0) {
                                return const SizedBox.shrink();
                              }
                              return Padding(
                                padding: const EdgeInsets.only(top: 6),
                                child: Text(
                                  dateFormat.format(trend[i].date),
                                  style: labelStyle,
                                ),
                              );
                            },
                          ),
                        ),
                      ),
                      borderData: FlBorderData(show: false),
                      lineTouchData: LineTouchData(
                        touchTooltipData: LineTouchTooltipData(
                          getTooltipColor: (_) => context.palette.textPrimary,
                          tooltipRoundedRadius: 8,
                          // Keep the bubble inside the chart. Without these
                          // it is drawn above the touched point regardless of
                          // room, so the highest bar — the one most worth
                          // reading — had its date and amount clipped by the
                          // top edge.
                          fitInsideVertically: true,
                          fitInsideHorizontally: true,
                          getTooltipItems: (touchedSpots) => [
                            for (final spot in touchedSpots)
                              LineTooltipItem(
                                // The date as well as the amount: the axis
                                // only labels every few days, so a touched
                                // point in between was otherwise unnamed.
                                '${Formatters.date(trend[spot.x.round()].date)}\n'
                                '${Formatters.currency(spot.y)}',
                                TextStyle(
                                  color: context.palette.surface,
                                  fontWeight: FontWeight.w700,
                                  fontSize: 13,
                                ),
                              ),
                          ],
                        ),
                        getTouchedSpotIndicator: (barData, indexes) => [
                          for (final _ in indexes)
                            TouchedSpotIndicatorData(
                              FlLine(
                                color: context.palette.primaryDark,
                                strokeWidth: 2,
                              ),
                              FlDotData(
                                getDotPainter: (spot, percent, bar, index) =>
                                    FlDotCirclePainter(
                                      radius: 4,
                                      color: context.palette.primary,
                                      strokeWidth: 2,
                                      strokeColor: context.palette.surface,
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
                          color: context.palette.primary,
                          barWidth: 3,
                          dotData: const FlDotData(show: false),
                          belowBarData: BarAreaData(
                            show: true,
                            color: context.palette.primary.withValues(alpha: 0.12),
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
            // An empty insight means the period is too short to say anything
            // honest about (a week). Hide the card rather than draw an empty
            // one — see data/insight_builder.dart.
            data: (insight) => insight.text.isEmpty
                ? const SizedBox.shrink()
                : Container(
              padding: const EdgeInsets.all(18),
              decoration: BoxDecoration(
                gradient: LinearGradient(
                  colors: [const Color(0xFF6C5CE7), context.palette.primary],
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
                  return Padding(
                    padding: const EdgeInsets.symmetric(vertical: 24),
                    child: Center(
                      child: Text(
                        'No transactions match.',
                        style: TextStyle(color: context.palette.textSecondary),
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
    final color = _tierColor(context, tier);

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
    final color = _tierColor(context, metric.score.tier);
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
                      color: context.palette.textPrimary,
                      borderRadius: BorderRadius.circular(8),
                    ),
                    child: Icon(
                      Icons.info_outline,
                      size: 14,
                      color: context.palette.textSecondary,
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
            backgroundColor: context.palette.divider,
            valueColor: AlwaysStoppedAnimation(color),
          ),
        ),
        const SizedBox(height: 5),
        Text(
          metric.detail,
          style: TextStyle(
            color: context.palette.textSecondary,
            fontSize: 11.5,
          ),
        ),
      ],
    );
  }
}

/// A round step for the spending axis, so labels read 100 / 200 / 300 rather
/// than 137.4 / 274.8. Targets four gridlines.
double _niceStep(double peak) {
  if (peak <= 0) return 25;
  final raw = peak / 4;
  final magnitude = math.pow(10, (math.log(raw) / math.ln10).floor()).toDouble();
  final normalized = raw / magnitude;
  final multiplier = normalized <= 1
      ? 1.0
      : normalized <= 2
          ? 2.0
          : normalized <= 5
              ? 5.0
              : 10.0;
  return multiplier * magnitude;
}

/// Axis-sized money: the full "THB 1,250.00" does not fit a tick label.
String _compactBaht(double value) {
  if (value >= 1000) {
    final thousands = value / 1000;
    final text = thousands >= 10
        ? thousands.round().toString()
        : thousands.toStringAsFixed(1).replaceFirst(RegExp(r'\.0$'), '');
    return '$text' 'k';
  }
  return value.round().toString();
}

/// One donut slice, independent of whether it came from a category or a
/// subcategory — both donuts label their slices the same way.
class _Slice {
  const _Slice({required this.label, required this.value, required this.color});

  final String label;
  final double value;
  final Color color;
}

/// Below this share of the total, a slice's arc is too narrow to hold its
/// own amount, and the label goes outside on a leader line instead.
const _insideLabelMinShare = 0.08;

const _donutHeight = 268.0;
const _donutCenterRadius = 54.0;
const _donutRingWidth = 40.0;

List<PieChartSectionData> _donutSections(
  BuildContext context,
  List<_Slice> slices,
  double total, {
  String? dimmedExcept,
}) {
  return [
    for (final slice in slices)
      () {
        final share = total <= 0 ? 0.0 : slice.value / total;
        final fitsInside = share >= _insideLabelMinShare;
        final dimmed = dimmedExcept != null && dimmedExcept != slice.label;
        return PieChartSectionData(
          value: slice.value,
          color: slice.color.withValues(alpha: dimmed ? 0.35 : 1),
          radius: _donutRingWidth,
          showTitle: fitsInside,
          title: _compactBaht(slice.value),
          titleStyle: const TextStyle(
            color: Colors.white,
            fontWeight: FontWeight.w700,
            fontSize: 11,
          ),
          // Small slices get an outside label with a short leader, because a
          // 2%-wide arc cannot hold the text and a chart that only labels
          // what happens to fit leaves the small categories unreadable.
          badgeWidget:
              fitsInside ? null : _OutsideSliceLabel(slice: slice, dimmed: dimmed),
          badgePositionPercentageOffset: 1.55,
        );
      }(),
  ];
}

/// The amount for a slice too thin to hold it, sitting just outside the ring
/// with a stub of a leader line pointing back at its arc.
class _OutsideSliceLabel extends StatelessWidget {
  const _OutsideSliceLabel({required this.slice, required this.dimmed});

  final _Slice slice;
  final bool dimmed;

  @override
  Widget build(BuildContext context) {
    return Opacity(
      opacity: dimmed ? 0.4 : 1,
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Container(width: 7, height: 1.4, color: slice.color),
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 5, vertical: 2),
            decoration: BoxDecoration(
              color: context.palette.surface,
              borderRadius: BorderRadius.circular(6),
              border: Border.all(color: slice.color, width: 1),
            ),
            child: Text(
              _compactBaht(slice.value),
              style: TextStyle(
                color: slice.color,
                fontWeight: FontWeight.w700,
                fontSize: 10,
              ),
            ),
          ),
        ],
      ),
    );
  }
}

/// A legend row carrying the exact amount and share.
///
/// The donut labels are abbreviated to fit the geometry ("1.2k"); this is
/// where the real number lives, for every slice including the ones too small
/// to label on the chart at all.
class _LegendRow extends StatelessWidget {
  const _LegendRow({
    required this.slice,
    required this.total,
    this.onTap,
    this.dimmed = false,
    this.leading,
  });

  final _Slice slice;
  final double total;
  final VoidCallback? onTap;
  final bool dimmed;
  final Widget? leading;

  @override
  Widget build(BuildContext context) {
    final share = total <= 0 ? 0.0 : slice.value / total * 100;
    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(10),
      child: Opacity(
        opacity: dimmed ? 0.4 : 1,
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 4, vertical: 7),
          child: Row(
            children: [
              leading ??
                  Container(
                    width: 10,
                    height: 10,
                    decoration: BoxDecoration(
                      color: slice.color,
                      shape: BoxShape.circle,
                    ),
                  ),
              const SizedBox(width: 10),
              Expanded(
                child: Text(
                  slice.label,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(
                    fontWeight: FontWeight.w600,
                    fontSize: 13,
                  ),
                ),
              ),
              const SizedBox(width: 8),
              Text(
                Formatters.currency(slice.value),
                style: const TextStyle(
                  fontWeight: FontWeight.w700,
                  fontSize: 13,
                ),
              ),
              const SizedBox(width: 8),
              SizedBox(
                width: 42,
                child: Text(
                  '${share.toStringAsFixed(share >= 10 ? 0 : 1)}%',
                  textAlign: TextAlign.right,
                  style: TextStyle(
                    color: context.palette.textSecondary,
                    fontSize: 12,
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
