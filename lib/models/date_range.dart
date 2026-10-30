class DateRange {
  const DateRange(this.start, this.end);

  final DateTime start;
  final DateTime end;

  bool contains(DateTime d) =>
      !d.isBefore(start) && d.isBefore(end.add(const Duration(days: 1)));

  factory DateRange.thisWeek(DateTime now) {
    final start = now.subtract(Duration(days: now.weekday - 1));
    final startDay = DateTime(start.year, start.month, start.day);
    return DateRange(startDay, startDay.add(const Duration(days: 6)));
  }

  factory DateRange.thisMonth(DateTime now) {
    final start = DateTime(now.year, now.month, 1);
    final end = DateTime(now.year, now.month + 1, 0);
    return DateRange(start, end);
  }

  factory DateRange.thisYear(DateTime now) {
    return DateRange(DateTime(now.year, 1, 1), DateTime(now.year, 12, 31));
  }

  bool get isCalendarMonth {
    final lastDay = DateTime(start.year, start.month + 1, 0).day;
    return start.day == 1 &&
        end.day == lastDay &&
        start.month == end.month &&
        start.year == end.year;
  }

  bool get isCalendarYear =>
      start.month == 1 &&
      start.day == 1 &&
      end.month == 12 &&
      end.day == 31 &&
      start.year == end.year;

  /// The budget for this span, from the user's one MONTHLY figure: itself
  /// for a calendar month, twelve of it for a calendar year, and null for
  /// anything else. A week has no budget — there is no weekly figure, and
  /// a pro-rated one swings on whether rent happens to land inside it.
  ///
  /// The one place this rule lives, so the health score and the insight
  /// card cannot disagree. Before it, the health score compared a whole
  /// year's spending against a single month's budget.
  double? budgetFor(double monthly) {
    if (monthly <= 0) return null;
    if (isCalendarMonth) return monthly;
    if (isCalendarYear) return monthly * 12;
    return null;
  }

  @override
  bool operator ==(Object other) =>
      other is DateRange && other.start == start && other.end == end;

  @override
  int get hashCode => Object.hash(start, end);
}

class DailyTotal {
  DailyTotal(this.date, this.amount);

  final DateTime date;
  final double amount;
}
