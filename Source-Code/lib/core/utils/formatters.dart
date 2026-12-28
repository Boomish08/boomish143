import 'package:intl/intl.dart';

import 'date_x.dart';

/// Shared, consistent formatting for money, dates and friendly labels.
class AppFormatters {
  AppFormatters._();

  static const String currencySymbol = '₹';

  static final NumberFormat _wholeCurrency = NumberFormat.currency(
    locale: 'en_IN',
    symbol: currencySymbol,
    decimalDigits: 0,
  );
  static final NumberFormat _decimalCurrency = NumberFormat.currency(
    locale: 'en_IN',
    symbol: currencySymbol,
    decimalDigits: 2,
  );

  static String currency(num amount, {bool forceDecimals = false}) {
    final hasFraction = (amount - amount.truncate()).abs() > 0.004;
    final formatter = forceDecimals || hasFraction
        ? _decimalCurrency
        : _wholeCurrency;
    return formatter.format(amount);
  }

  static String currencyExact(num amount) => _decimalCurrency.format(amount);

  /// Plain number for text fields and CSV cells (no symbol, no grouping).
  static String amountInput(num amount) {
    final rounded = roundToTwo(amount);
    if ((rounded - rounded.truncate()).abs() < 0.005) {
      return rounded.toStringAsFixed(0);
    }
    return rounded.toStringAsFixed(2);
  }

  static String amountPlain(num amount) =>
      roundToTwo(amount).toStringAsFixed(2);

  static double roundToTwo(num value) => (value * 100).round() / 100;

  static double? parseAmount(String? raw) {
    if (raw == null) return null;
    final cleaned = raw.replaceAll(RegExp(r'[₹,\s]'), '').trim();
    if (cleaned.isEmpty) return null;
    return double.tryParse(cleaned);
  }

  static String shortDate(DateTime date) =>
      DateFormat('d MMM yyyy').format(date);

  static String dayMonth(DateTime date) => DateFormat('d MMM').format(date);

  static String weekdayDate(DateTime date) =>
      DateFormat('EEE, d MMM').format(date);

  static String weekdayDateYear(DateTime date) =>
      DateFormat('EEE, d MMM yyyy').format(date);

  static String fullDate(DateTime date) =>
      DateFormat('EEEE, d MMMM yyyy').format(date);

  static String monthYear(DateTime date) =>
      DateFormat('MMMM yyyy').format(date);

  static String monthShort(DateTime date) => DateFormat('MMM').format(date);

  static String weekdayShort(DateTime date) => DateFormat('EEE').format(date);

  static String isoDate(DateTime date) => DateFormat('yyyy-MM-dd').format(date);

  static String fileStamp(DateTime date) =>
      DateFormat('yyyyMMdd-HHmmss').format(date);

  static String time(DateTime date) => DateFormat('h:mm a').format(date);

  /// "Today", "Tomorrow", "In 5 days" or "3 days ago" for an event date.
  static String relativeDay(DateTime date, DateTime today) {
    final days = daysBetween(today, date);
    return switch (days) {
      0 => 'Today',
      1 => 'Tomorrow',
      -1 => 'Yesterday',
      _ when days > 1 => 'In $days days',
      _ => '${-days} days ago',
    };
  }

  /// Deadline phrasing that calls out overdue balances.
  static String deadlineLabel(DateTime dueDate, DateTime today) {
    final days = daysBetween(today, dueDate);
    return switch (days) {
      0 => 'Due today',
      1 => 'Due tomorrow',
      _ when days > 1 => 'Due in $days days',
      _ => 'Overdue by ${-days} ${-days == 1 ? 'day' : 'days'}',
    };
  }

  static String greeting(DateTime now) {
    if (now.hour < 12) return 'Good morning';
    if (now.hour < 17) return 'Good afternoon';
    return 'Good evening';
  }

  static String compactNumber(num value) {
    if (value >= 10000000) {
      return '${_trimZero(value / 10000000)} Cr';
    }
    if (value >= 100000) {
      return '${_trimZero(value / 100000)} L';
    }
    if (value >= 1000) {
      return '${_trimZero(value / 1000)}k';
    }
    return value.toStringAsFixed(0);
  }

  static String _trimZero(double value) {
    final fixed = value.toStringAsFixed(1);
    return fixed.endsWith('.0') ? fixed.substring(0, fixed.length - 2) : fixed;
  }
}
