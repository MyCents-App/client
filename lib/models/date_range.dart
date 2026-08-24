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
