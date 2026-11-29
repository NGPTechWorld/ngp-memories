import 'package:intl/intl.dart';

import '/core/utils/helper/format_helper.dart';

/// Every date and time the app shows goes through here. Times use the 12-hour clock in both
/// languages: «٩:٠٠ م» in Arabic (Arabic-Indic digits, ص/م), "9:00 PM" in English.
String formatClock(int hour, int minute, String languageCode) {
  final hour12 = hour % 12 == 0 ? 12 : hour % 12;
  final isPm = hour >= 12;
  final String period;
  if (languageCode == 'ar') {
    period = isPm ? 'م' : 'ص';
  } else {
    period = isPm ? 'PM' : 'AM';
  }
  final text = '$hour12:${minute.toString().padLeft(2, '0')} $period';
  return localizeDigits(text, languageCode);
}

/// A time of day stored as minutes after midnight (the schedule setting).
String formatMinuteOfDay(int minuteOfDay, String languageCode) =>
    formatClock(minuteOfDay ~/ 60, minuteOfDay % 60, languageCode);

/// The wall-clock time of a local [DateTime].
String formatTime(DateTime local, String languageCode) =>
    formatClock(local.hour, local.minute, languageCode);

/// A local date with its time, e.g. "Nov 1, 2026 12:15 AM".
String formatDateTime(DateTime local, String languageCode) {
  final date = localizeDigits(
    DateFormat.yMMMd(languageCode).format(local),
    languageCode,
  );
  return '$date ${formatTime(local, languageCode)}';
}

/// A month heading, e.g. "November 2026".
String formatMonth(DateTime local, String languageCode) =>
    localizeDigits(DateFormat.yMMMM(languageCode).format(local), languageCode);

/// A local calendar [day] as people say it: today / yesterday, the weekday name within the last
/// week («لحدّ الخميس»), otherwise the date.
String formatDay(
  DateTime day,
  String languageCode, {
  required DateTime now,
  required String today,
  required String yesterday,
}) {
  final target = DateTime(day.year, day.month, day.day);
  final current = DateTime(now.year, now.month, now.day);
  final daysAgo = DateTime.utc(
    current.year,
    current.month,
    current.day,
  ).difference(DateTime.utc(target.year, target.month, target.day)).inDays;
  if (daysAgo == 0) return today;
  if (daysAgo == 1) return yesterday;
  final String text;
  if (daysAgo > 1 && daysAgo < 7) {
    text = DateFormat.EEEE(languageCode).format(target);
  } else {
    text = DateFormat.yMMMd(languageCode).format(target);
  }
  return localizeDigits(text, languageCode);
}

/// A past instant for "last attempt" lines: the day as in [formatDay] plus the local time.
String formatMoment(
  DateTime utc,
  String languageCode, {
  required DateTime now,
  required String today,
  required String yesterday,
}) {
  final local = utc.toLocal();
  final day = formatDay(
    local,
    languageCode,
    now: now,
    today: today,
    yesterday: yesterday,
  );
  return '$day ${formatTime(local, languageCode)}';
}

String weekdayName(int weekday, String languageCode) {
  // 2024-01-01 was a Monday.
  final date = DateTime(2024, 1, weekday);
  return DateFormat.EEEE(languageCode).format(date);
}
