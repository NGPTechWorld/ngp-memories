import 'package:flutter_test/flutter_test.dart';
import 'package:intl/date_symbol_data_local.dart';
import 'package:phone_app/core/utils/helper/date_helper.dart';

void main() {
  setUpAll(() async {
    await initializeDateFormatting('ar');
    await initializeDateFormatting('en');
  });

  group('formatClock (12-hour)', () {
    test('Arabic: h:mm with ص/م and Arabic-Indic digits', () {
      expect(formatClock(21, 0, 'ar'), '٩:٠٠ م');
      expect(formatClock(8, 5, 'ar'), '٨:٠٥ ص');
    });

    test('English: h:mm AM/PM', () {
      expect(formatClock(21, 0, 'en'), '9:00 PM');
      expect(formatClock(8, 5, 'en'), '8:05 AM');
    });

    test('midnight is 12 AM, noon is 12 PM', () {
      expect(formatClock(0, 0, 'en'), '12:00 AM');
      expect(formatClock(12, 0, 'en'), '12:00 PM');
      expect(formatClock(0, 0, 'ar'), '١٢:٠٠ ص');
      expect(formatClock(12, 0, 'ar'), '١٢:٠٠ م');
      expect(formatClock(23, 59, 'en'), '11:59 PM');
      expect(formatClock(0, 30, 'ar'), '١٢:٣٠ ص');
    });

    test('a minute of the day and a DateTime use the same format', () {
      expect(formatMinuteOfDay(21 * 60, 'ar'), '٩:٠٠ م');
      expect(formatTime(DateTime(2026, 11, 28, 13, 7), 'en'), '1:07 PM');
    });
  });

  group('formatMoment', () {
    final now = DateTime(2026, 11, 28, 15);

    test('day plus the 12-hour local time', () {
      final at = DateTime(2026, 11, 28, 21).toUtc();
      expect(
        formatMoment(at, 'ar', now: now, today: 'اليوم', yesterday: 'مبارح'),
        'اليوم ٩:٠٠ م',
      );
      expect(
        formatMoment(at, 'en', now: now, today: 'today', yesterday: 'Y'),
        'today 9:00 PM',
      );
    });

    test('a date with its time', () {
      final at = DateTime(2026, 11, 1, 0, 15);
      expect(formatDateTime(at, 'en'), 'Nov 1, 2026 12:15 AM');
      expect(formatDateTime(at, 'ar'), endsWith('١٢:١٥ ص'));
      expect(formatDateTime(at, 'ar'), isNot(contains('1')));
    });
  });

  group('days', () {
    final now = DateTime(2026, 11, 28, 15); // Saturday
    String day(DateTime d, String lang) =>
        formatDay(d, lang, now: now, today: 'T', yesterday: 'Y');

    test('today, yesterday, weekday within a week, else a date', () {
      expect(day(DateTime(2026, 11, 28), 'ar'), 'T');
      expect(day(DateTime(2026, 11, 27), 'ar'), 'Y');
      expect(day(DateTime(2026, 11, 26), 'ar'), 'الخميس');
      expect(day(DateTime(2026, 11, 26), 'en'), 'Thursday');
      expect(day(DateTime(2026, 11, 1), 'en'), 'Nov 1, 2026');
      expect(day(DateTime(2026, 11, 1), 'ar'), isNot(contains('1')));
    });

    test('weekday names', () {
      expect(weekdayName(DateTime.thursday, 'ar'), 'الخميس');
      expect(weekdayName(DateTime.monday, 'en'), 'Monday');
    });

    test('month headings', () {
      expect(formatMonth(DateTime(2026, 11, 3), 'en'), 'November 2026');
      expect(formatMonth(DateTime(2026, 11, 3), 'ar'), contains('٢٠٢٦'));
    });
  });
}
