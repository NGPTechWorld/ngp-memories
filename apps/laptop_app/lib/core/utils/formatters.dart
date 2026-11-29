import 'package:get/get.dart';

import 'package:laptop_app/core/utils/string_manager.dart';

/// Display formatting for numbers, days and times. Data stays UTC; only these helpers convert to
/// local time.
abstract final class Formatters {
  static const _easternDigits = [
    '٠',
    '١',
    '٢',
    '٣',
    '٤',
    '٥',
    '٦',
    '٧',
    '٨',
    '٩',
  ];

  static String get _language => Get.locale?.languageCode ?? 'ar';

  /// Arabic uses Arabic-Indic digits (brand guide: «بقي ١٧ صورة»).
  static String digits(String text, {String? language}) {
    if ((language ?? _language) != 'ar') return text;
    return text.replaceAllMapped(
      RegExp('[0-9]'),
      (m) => _easternDigits[int.parse(m[0]!)],
    );
  }

  static String count(int value, {String? language}) =>
      digits('$value', language: language);

  static String _two(int value) => value.toString().padLeft(2, '0');

  /// The 12-hour clock every shown time uses: «٩:٠٧ ص» / "9:07 AM". Midnight is 12:00 AM (ص),
  /// noon 12:00 PM (م). [local] is already local time.
  static String clock(DateTime local, {String? language}) {
    final lang = language ?? _language;
    final hour = local.hour % 12 == 0 ? 12 : local.hour % 12;
    final morning = local.hour < 12;
    final suffix = lang == 'ar'
        ? (morning ? 'ص' : 'م')
        : (morning ? 'AM' : 'PM');
    return digits('$hour:${_two(local.minute)} $suffix', language: lang);
  }

  /// A date plus the 12-hour clock, for gallery items and other exact moments. [local] and [now]
  /// are local.
  static String dateTime(DateTime local, DateTime now, {String? language}) =>
      '${date(local, now, language: language)} ${clock(local, language: language)}';

  /// The covered-through day, as the brand writes it: «لحدّ الخميس» within the last week, a date
  /// otherwise. [day] and [now] are local.
  static String coverageDay(DateTime day, DateTime now, {String? language}) {
    final today = DateTime(now.year, now.month, now.day);
    final target = DateTime(day.year, day.month, day.day);
    final daysAgo = today.difference(target).inDays;
    if (daysAgo == 0) return StringManager.dayToday.tr;
    if (daysAgo == 1) return StringManager.dayYesterday.tr;
    if (daysAgo > 1 && daysAgo < 7) {
      return StringManager.weekday(target.weekday).tr;
    }
    return date(target, now, language: language);
  }

  /// «٢٦ تشرين الثاني» / "26 November", with the year when it is not this year.
  static String date(DateTime local, DateTime now, {String? language}) {
    final month = StringManager.month(local.month).tr;
    final year = local.year == now.year ? '' : ' ${local.year}';
    return digits('${local.day} $month$year', language: language);
  }

  /// "Today 2:05 PM", "Yesterday 9:12 AM", a weekday + time within a week, else a date.
  static String moment(DateTime utc, DateTime nowUtc, {String? language}) {
    final local = utc.toLocal();
    final now = nowUtc.toLocal();
    final time = clock(local, language: language);
    final today = DateTime(now.year, now.month, now.day);
    final daysAgo = today
        .difference(DateTime(local.year, local.month, local.day))
        .inDays;
    if (daysAgo <= 0) return StringManager.dayTodayAt.trParams({'time': time});
    if (daysAgo == 1) {
      return StringManager.dayYesterdayAt.trParams({'time': time});
    }
    if (daysAgo < 7) return '${StringManager.weekday(local.weekday).tr} $time';
    return date(local, now, language: language);
  }

  /// «تشرين الثاني ٢٠٢٦» / "November 2026", for the gallery's month groups.
  static String monthYear(int year, int month, {String? language}) =>
      digits('${StringManager.month(month).tr} $year', language: language);

  /// "3.2 MB" with a translated unit; one decimal under 10.
  static String fileSize(int bytes, {String? language}) {
    const kb = 1024;
    String scaled(double value, String key) => key.trParams({
      'value': digits(
        value < 10 ? value.toStringAsFixed(1) : value.round().toString(),
        language: language,
      ),
    });
    if (bytes < kb * kb) return scaled(bytes / kb, StringManager.sizeKb);
    if (bytes < kb * kb * kb) {
      return scaled(bytes / (kb * kb), StringManager.sizeMb);
    }
    return scaled(bytes / (kb * kb * kb), StringManager.sizeGb);
  }

  /// mm:ss for the QR expiry.
  static String countdown(Duration remaining, {String? language}) {
    final seconds = remaining.inSeconds.clamp(0, 359999);
    return digits(
      '${_two(seconds ~/ 60)}:${_two(seconds % 60)}',
      language: language,
    );
  }

  static String percent(double fraction, {String? language}) =>
      digits('${(fraction * 100).round()}%', language: language);
}
