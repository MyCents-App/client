import '../models/category.dart';
import '../models/date_range.dart';

/// Everything the insight card is allowed to reason about.
///
/// A plain value object with no repository or network behind it, so the rules
/// below can be tested directly — the previous version of this card was a
/// single `max()` buried in an API call and could not be exercised at all.
class InsightFacts {
  const InsightFacts({
    required this.range,
    required this.now,
    required this.total,
    required this.previousTotal,
    required this.budget,
    required this.byCategory,
    required this.previousByCategory,
  });

  final DateRange range;
  final DateTime now;

  /// Spending in [range], and in the comparison window the SERVER chose.
  /// That window is "the same stage of the previous period", not the days
  /// immediately before — on 10 September, this month is Sep 1-10 and the
  /// honest comparison is Aug 1-10. Recomputing it here would fork that rule.
  final double total;
  final double previousTotal;

  /// The user's monthly budget, or 0 when they have not set one.
  final double budget;

  final Map<Category, double> byCategory;
  final Map<Category, double> previousByCategory;

  /// Whether [range] is one whole calendar month.
  ///
  /// The budget is a MONTHLY figure, so pacing it against a week or a year
  /// would be comparing different units.
  bool get isCalendarMonth {
    final lastDay = DateTime(range.start.year, range.start.month + 1, 0).day;
    return range.start.day == 1 &&
        range.end.day == lastDay &&
        range.start.month == range.end.month &&
        range.start.year == range.end.year;
  }

  bool get isCurrentPeriod => range.contains(now);

  int get lengthInDays => range.end.difference(range.start).inDays + 1;

  /// What to call this span in a sentence.
  String get periodNoun {
    if (isCalendarMonth) return 'month';
    if (lengthInDays <= 8) return 'week';
    if (lengthInDays >= 360) return 'year';
    return 'period';
  }

  /// Whether this span is long enough to say anything honest about.
  ///
  /// Month and year only. A week is too short: a single rent or utility
  /// payment lands inside one week and none of the next, so both the budget
  /// pace and the week-on-week comparison would report a spike that says
  /// nothing about how the person is actually spending. Silence beats a
  /// confident wrong sentence.
  bool get supportsInsight => periodNoun == 'month' || periodNoun == 'year';

  /// The budget that applies to THIS span.
  ///
  /// The user sets one monthly figure, so any other period gets a pro-rated
  /// share of it at the same daily rate — 12 months over 365.25 days, which
  /// keeps a week worth the same whichever month it falls in. A calendar
  /// month uses the figure itself rather than 30-point-something days of
  /// daily rate, because that is the number the user actually typed.
  double get periodBudget {
    if (budget <= 0) return 0;
    if (isCalendarMonth) return budget;
    return budget * 12 / 365.25 * lengthInDays;
  }

  /// How far through the period we are, 0..1. A finished period is 1.
  double get elapsedFraction {
    final totalDays = range.end.difference(range.start).inDays + 1;
    if (totalDays <= 0) return 1;
    if (!isCurrentPeriod) return 1;
    final elapsed = now.difference(range.start).inDays + 1;
    return (elapsed / totalDays).clamp(0.0, 1.0);
  }

  int get daysLeft {
    if (!isCurrentPeriod) return 0;
    return range.end.difference(now).inDays.clamp(0, 366);
  }
}

/// Builds the sentence shown on the Analytics insight card.
///
/// Rule-based on purpose: the advisor's "no API in production" rule rules out
/// an LLM at serve time, and the previous card ("X is your largest category")
/// restated something the donut already showed. These rules answer the two
/// questions the numbers can actually settle — am I on track against my
/// budget, and am I spending more than I was.
///
/// Every branch states something checkable. Nothing here estimates, predicts
/// or advises.
String buildInsightText(InsightFacts f) {
  // Empty string means "show nothing at all"; the card hides itself rather
  // than rendering a blank box. See [InsightFacts.supportsInsight].
  if (!f.supportsInsight) return '';
  if (f.total <= 0) {
    return 'No spending recorded for this period yet.';
  }

  final headline = _budgetSentence(f) ?? _comparisonSentence(f);
  final support = headline == null
      ? _categorySentence(f)
      : (_budgetSentence(f) != null
          ? _comparisonSentence(f) ?? _categorySentence(f)
          : _categorySentence(f));

  final parts = [?headline, ?support];
  if (parts.isEmpty) return _largestCategoryFallback(f);
  return parts.join(' ');
}

/// Budget pace, for whichever span is on screen.
///
/// A year is pro-rated from the monthly figure (see
/// [InsightFacts.periodBudget]) and the sentence says so, because
/// "your ฿119,918 budget" would be a number the user never set. Past periods
/// are reported in the past tense rather than skipped — "did I keep to it" is
/// worth answering after the fact.
String? _budgetSentence(InsightFacts f) {
  if (f.budget <= 0) return null;
  final target = f.periodBudget;
  if (target <= 0) return null;

  final noun = f.periodNoun;
  final used = f.total / target;
  final usedPct = (used * 100).round();

  // A month says "your ฿10,000 budget" — it is theirs, verbatim. Any other
  // span has to admit the figure was derived, or it looks invented.
  final target_ = _money(target);
  final derived = f.isCalendarMonth
      ? 'your $target_ budget'
      : "this $noun's $target_ share of your ${_money(f.budget)} monthly "
          'budget';

  if (!f.isCurrentPeriod) {
    return used > 1
        ? 'You finished this $noun ${_money(f.total - target)} over $derived.'
        : 'You finished this $noun at $usedPct% of $derived.';
  }

  final left = target - f.total;
  final days = f.daysLeft;
  if (left < 0) {
    return 'You are ${_money(-left)} over $derived with $days '
        '${_plural(days, "day")} still to go.';
  }

  // Ahead of pace only counts as news when it is clearly ahead — a couple of
  // percent either side of the elapsed fraction is noise, not a trend.
  final elapsedPct = (f.elapsedFraction * 100).round();
  if (used > f.elapsedFraction + 0.10) {
    return "You've used $usedPct% of $derived $elapsedPct% of the way "
        'through the $noun — ${_money(left)} left for $days '
        '${_plural(days, "day")}.';
  }
  return '${_money(left)} of $derived left, with $days '
      '${_plural(days, "day")} to go.';
}

/// This period against the same stage of the last one.
String? _comparisonSentence(InsightFacts f) {
  if (f.previousTotal <= 0) return null;
  final change = (f.total - f.previousTotal) / f.previousTotal * 100;
  final magnitude = change.abs().round();
  final noun = f.periodNoun;
  final stage = f.isCurrentPeriod
      ? 'the same point last $noun'
      : 'last $noun';
  if (magnitude < 5) {
    return "That's about the same as $stage.";
  }
  final direction = change > 0 ? 'more' : 'less';
  return "That's $magnitude% $direction than $stage "
      '(${_money(f.previousTotal)}).';
}

/// The category that moved most, in money rather than percentage — a 300%
/// jump on a ฿20 line is not what anyone means by "spending more".
String? _categorySentence(InsightFacts f) {
  if (f.previousByCategory.isEmpty) return null;
  Category? mover;
  double biggest = 0;
  for (final entry in f.byCategory.entries) {
    final delta = entry.value - (f.previousByCategory[entry.key] ?? 0);
    if (delta.abs() > biggest.abs()) {
      biggest = delta;
      mover = entry.key;
    }
  }
  if (mover == null || biggest.abs() < 1) return null;
  final direction = biggest > 0 ? 'up' : 'down';
  return '${mover.label} is $direction ${_money(biggest.abs())}.';
}

String _largestCategoryFallback(InsightFacts f) {
  if (f.byCategory.isEmpty) {
    return 'No spending recorded for this period yet.';
  }
  final top = f.byCategory.entries.reduce((a, b) => a.value >= b.value ? a : b);
  final share = f.total > 0 ? (top.value / f.total * 100).round() : 0;
  return '${top.key.label} is your largest category this period, '
      'at $share% of what you spent.';
}

/// Whole baht. The card is a sentence, not a ledger, and satang here reads
/// as false precision.
String _money(double amount) {
  final rounded = amount.round();
  final digits = rounded.abs().toString();
  final buffer = StringBuffer();
  for (var i = 0; i < digits.length; i++) {
    if (i > 0 && (digits.length - i) % 3 == 0) buffer.write(',');
    buffer.write(digits[i]);
  }
  return '฿$buffer';
}

String _plural(int n, String word) => n == 1 ? word : '${word}s';
