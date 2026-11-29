import 'package:flutter_test/flutter_test.dart';
import 'package:intl/date_symbol_data_local.dart';
import 'package:phone_app/core/utils/helper/format_helper.dart';
import 'package:phone_app/core/utils/helper/schedule_helper.dart';

void main() {
  setUpAll(() async {
    await initializeDateFormatting('ar');
    await initializeDateFormatting('en');
  });

  group('nextScheduledSlot', () {
    const thursday = DateTime.thursday;
    const nine = 21 * 60;

    test('later the same Thursday', () {
      final now = DateTime(2026, 11, 26, 10); // a Thursday
      expect(
        nextScheduledSlot(now: now, weekday: thursday, minuteOfDay: nine),
        DateTime(2026, 11, 26, 21),
      );
    });

    test('exactly at the slot moves to next week', () {
      final now = DateTime(2026, 11, 26, 21);
      expect(
        nextScheduledSlot(now: now, weekday: thursday, minuteOfDay: nine),
        DateTime(2026, 12, 3, 21),
      );
    });

    test('from a Saturday to the coming Thursday, across a month end', () {
      final now = DateTime(2026, 11, 28, 12);
      expect(
        nextScheduledSlot(now: now, weekday: thursday, minuteOfDay: nine),
        DateTime(2026, 12, 3, 21),
      );
    });

    test(
      'keeps the wall-clock time on every day of a year, DST days included',
      () {
        // On a host zone with DST (e.g. Europe: 2026-03-29, 2026-10-25) a slot computed by adding
        // hours would move by one; calendar fields keep 21:00.
        for (var day = 0; day < 366; day++) {
          for (final hour in [0, 3, 12, 22]) {
            final now = DateTime(2026, 1, 1 + day, hour);
            final slot = nextScheduledSlot(
              now: now,
              weekday: thursday,
              minuteOfDay: nine,
            );
            expect(slot.weekday, thursday, reason: '$now');
            expect(slot.hour, 21, reason: '$now');
            expect(slot.minute, 0, reason: '$now');
            expect(slot.isAfter(now), isTrue, reason: '$now');
            expect(
              slot.difference(now),
              lessThanOrEqualTo(const Duration(days: 7, hours: 1)),
              reason: '$now',
            );
          }
        }
      },
    );

    test('across the European spring and autumn DST changes', () {
      // Saturday before each change → the Thursday after it, still 21:00 local.
      expect(
        nextScheduledSlot(
          now: DateTime(2026, 3, 28, 12),
          weekday: thursday,
          minuteOfDay: nine,
        ),
        DateTime(2026, 4, 2, 21),
      );
      expect(
        nextScheduledSlot(
          now: DateTime(2026, 10, 24, 12),
          weekday: thursday,
          minuteOfDay: nine,
        ),
        DateTime(2026, 10, 29, 21),
      );
    });

    test('keeps minutes', () {
      final now = DateTime(2026, 11, 30, 8); // Monday
      expect(
        nextScheduledSlot(
          now: now,
          weekday: DateTime.monday,
          minuteOfDay: 7 * 60 + 45,
        ),
        DateTime(2026, 12, 7, 7, 45),
      );
    });
  });

  group('format', () {
    test('Arabic digits only in Arabic', () {
      expect(localizeDigits('17 / 2026', 'ar'), '١٧ / ٢٠٢٦');
      expect(localizeDigits('17', 'en'), '17');
      expect(formatCount(25, 'ar'), '٢٥');
    });
  });
}
