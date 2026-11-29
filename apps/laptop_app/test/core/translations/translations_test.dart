import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';

void main() {
  Map<String, Object?> read(String code) =>
      jsonDecode(File('assets/lang/$code.json').readAsStringSync())
          as Map<String, Object?>;

  /// Every `static const x = 'key'` in StringManager, plus the generated weekday/month keys.
  Set<String> declaredKeys() {
    final source = File(
      'lib/core/utils/string_manager.dart',
    ).readAsStringSync();
    return {
      for (final m in RegExp(
        r"static const \w+ = '([a-z0-9_]+)';",
      ).allMatches(source))
        m[1]!,
      for (var i = 1; i <= 7; i++) 'weekday_$i',
      for (var i = 1; i <= 12; i++) 'month_$i',
    };
  }

  test('ar.json and en.json have exactly the StringManager keys', () {
    final keys = declaredKeys();
    expect(read('ar').keys.toSet(), keys);
    expect(read('en').keys.toSet(), keys);
  });

  test('no empty texts and placeholders match between languages', () {
    final ar = read('ar');
    final en = read('en');
    final placeholder = RegExp(r'@\w+');
    for (final key in ar.keys) {
      expect((ar[key]! as String).trim(), isNotEmpty, reason: key);
      expect(
        placeholder.allMatches(ar[key]! as String).map((m) => m[0]).toSet(),
        placeholder.allMatches(en[key]! as String).map((m) => m[0]).toSet(),
        reason: key,
      );
    }
  });

  test('brand guide copy is used verbatim', () {
    final ar = read('ar');
    final en = read('en');
    expect(
      ar['coverage_all_safe'],
      'جميع صورك وفيديوهاتك محفوظة على الحاسوب ومتحقَّق منها.',
    );
    expect(
      en['coverage_all_safe'],
      'All your photos and videos are backed up to your computer and verified.',
    );
    expect(ar['coverage_none'], 'لا توجد نسخة متحقَّق منها على الحاسوب بعد');
    expect(ar['chip_copying'], 'جارٍ النسخ');
  });
}
