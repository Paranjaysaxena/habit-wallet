/// Calendar-day helpers. A "day" is always a UTC-midnight [DateTime] so that
/// adding days is never affected by daylight-saving shifts.
library;

typedef Day = DateTime;

Day dayOf(DateTime t) => DateTime.utc(t.year, t.month, t.day);

Day addDays(Day d, int n) => DateTime.utc(d.year, d.month, d.day + n);

String dayKey(Day d) =>
    '${d.year.toString().padLeft(4, '0')}-${d.month.toString().padLeft(2, '0')}-${d.day.toString().padLeft(2, '0')}';

Day parseDay(String s) {
  final p = s.split('-');
  return DateTime.utc(int.parse(p[0]), int.parse(p[1]), int.parse(p[2]));
}

int daysBetween(Day a, Day b) => b.difference(a).inDays;

bool sameDay(Day a, Day b) => a.year == b.year && a.month == b.month && a.day == b.day;

/// First day of the week containing [d]. [weekStart] uses DateTime weekday
/// numbering (1 = Monday, 7 = Sunday).
Day startOfWeek(Day d, int weekStart) {
  final diff = (d.weekday - weekStart + 7) % 7;
  return addDays(d, -diff);
}

Day startOfMonth(Day d) => DateTime.utc(d.year, d.month, 1);

Day endOfMonth(Day d) => DateTime.utc(d.year, d.month + 1, 0);

Iterable<Day> dayRange(Day from, Day to) sync* {
  for (var d = from; !d.isAfter(to); d = addDays(d, 1)) {
    yield d;
  }
}

const weekdayShort = ['M', 'T', 'W', 'T', 'F', 'S', 'S'];
const weekdayAbbr = ['Mon', 'Tue', 'Wed', 'Thu', 'Fri', 'Sat', 'Sun'];
