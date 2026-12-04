/// Small date helpers for friendly text like "today", "in 3 days", "2 days ago".
///
/// The server sends times in UTC ("2026-12-02T10:00:00Z"). Dart's DateTime
/// compares the actual moment in time, so comparisons work across time zones,
/// but *calendar days* must be counted in the phone's local time.
library;

/// How many calendar days from [from] to [to], in local time.
/// Today → 0, tomorrow → 1, yesterday → -1.
int calendarDaysBetween(DateTime from, DateTime to) {
  final a = from.toLocal();
  final b = to.toLocal();
  // Count with UTC dates so a daylight-saving change can't make a "day" 23 hours.
  return DateTime.utc(
    b.year,
    b.month,
    b.day,
  ).difference(DateTime.utc(a.year, a.month, a.day)).inDays;
}

/// "today", "tomorrow", "in 3 days", "yesterday", "3 days ago".
String relativeDay(DateTime when, {DateTime? now}) {
  final days = calendarDaysBetween(now ?? DateTime.now(), when);
  return switch (days) {
    0 => 'today',
    1 => 'tomorrow',
    -1 => 'yesterday',
    > 1 => 'in $days days',
    _ => '${-days} days ago',
  };
}

/// The last moment of the local day that contains [day] (23:59:59.999).
DateTime endOfDay(DateTime day) {
  final local = day.toLocal();
  return DateTime(
    local.year,
    local.month,
    local.day + 1,
  ).subtract(const Duration(milliseconds: 1));
}

/// Turns 1 → "1 day", 3 → "3 days".
String dayCount(int count) => count == 1 ? '1 day' : '$count days';

String capitalize(String text) =>
    text.isEmpty ? text : text[0].toUpperCase() + text.substring(1);
