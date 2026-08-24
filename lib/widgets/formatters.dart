import 'package:intl/intl.dart';

/// Centralized THB currency + date formatting. Never show `$`.
class Formatters {
  Formatters._();

  static final _currency = NumberFormat.currency(
    locale: 'en_US',
    symbol: '฿',
    decimalDigits: 2,
  );

  static final _date = DateFormat('d MMM yyyy');
  static final _dateTime = DateFormat('d MMM yyyy, h:mm a');
  static final _dayHeader = DateFormat('EEEE, d MMM');

  static String currency(double amount) => _currency.format(amount);

  static String date(DateTime d) => _date.format(d);

  static String dateTime(DateTime d) => _dateTime.format(d);

  static String dayHeader(DateTime d) {
    final now = DateTime.now();
    final today = DateTime(now.year, now.month, now.day);
    final target = DateTime(d.year, d.month, d.day);
    final diff = today.difference(target).inDays;
    if (diff == 0) return 'Today';
    if (diff == 1) return 'Yesterday';
    return _dayHeader.format(d);
  }
}
