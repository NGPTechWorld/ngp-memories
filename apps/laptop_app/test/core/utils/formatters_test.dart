import 'package:flutter_test/flutter_test.dart';

import 'package:laptop_app/core/utils/formatters.dart';

void main() {
  group('clock is 12-hour', () {
    String ar(int h, int m) =>
        Formatters.clock(DateTime(2026, 11, 28, h, m), language: 'ar');
    String en(int h, int m) =>
        Formatters.clock(DateTime(2026, 11, 28, h, m), language: 'en');

    test('Arabic: h:mm with ص / م and Arabic digits', () {
      expect(ar(0, 0), '١٢:٠٠ ص');
      expect(ar(0, 5), '١٢:٠٥ ص');
      expect(ar(9, 7), '٩:٠٧ ص');
      expect(ar(11, 59), '١١:٥٩ ص');
      expect(ar(12, 0), '١٢:٠٠ م');
      expect(ar(13, 5), '١:٠٥ م');
      expect(ar(23, 59), '١١:٥٩ م');
    });

    test('English: h:mm AM / PM', () {
      expect(en(0, 0), '12:00 AM');
      expect(en(0, 5), '12:05 AM');
      expect(en(9, 7), '9:07 AM');
      expect(en(11, 59), '11:59 AM');
      expect(en(12, 0), '12:00 PM');
      expect(en(13, 5), '1:05 PM');
      expect(en(23, 59), '11:59 PM');
    });
  });

  test('dateTime puts the 12-hour clock after the date', () {
    final now = DateTime(2026, 11, 28);
    expect(
      Formatters.dateTime(DateTime(2025, 3, 4, 0, 30), now, language: 'en'),
      '${Formatters.date(DateTime(2025, 3, 4), now, language: 'en')} '
      '12:30 AM',
    );
  });
}
