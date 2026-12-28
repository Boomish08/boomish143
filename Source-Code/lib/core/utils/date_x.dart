/// Date-only helpers. Notifyloop stores event dates and deadlines as local
/// midnight so a booking never shifts days when the clock changes.
extension DateOnlyX on DateTime {
  DateTime get dateOnly => DateTime(year, month, day);

  bool isSameDate(DateTime other) =>
      year == other.year && month == other.month && day == other.day;

  bool isBeforeDate(DateTime other) => dateOnly.isBefore(other.dateOnly);

  bool isAfterDate(DateTime other) => dateOnly.isAfter(other.dateOnly);
}

/// Whole calendar days from [from] to [to], immune to daylight-saving shifts.
int daysBetween(DateTime from, DateTime to) {
  final a = DateTime.utc(from.year, from.month, from.day);
  final b = DateTime.utc(to.year, to.month, to.day);
  return b.difference(a).inDays;
}

DateTime addCalendarDays(DateTime date, int days) =>
    DateTime(date.year, date.month, date.day + days);

/// Local midnight at the end of [date]'s day.
DateTime endOfDay(DateTime date) =>
    DateTime(date.year, date.month, date.day, 23, 59, 59, 999);

DateTime monthStart(DateTime date) => DateTime(date.year, date.month, 1);

DateTime addMonths(DateTime month, int delta) =>
    DateTime(month.year, month.month + delta, 1);

int daysInMonth(int year, int month) => DateTime(year, month + 1, 0).day;

/// Monday-first weekday index: Monday = 0 ... Sunday = 6.
int mondayFirstWeekday(DateTime date) => date.weekday - DateTime.monday;
