const List<String> _arabicIndicDigits = [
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

/// Arabic UI text uses Arabic-Indic digits («بقي ١٧ صورة»); English keeps 0-9.
String localizeDigits(String text, String languageCode) {
  if (languageCode != 'ar') return text;
  return text.replaceAllMapped(
    RegExp('[0-9]'),
    (match) => _arabicIndicDigits[int.parse(match.group(0)!)],
  );
}

String formatCount(int count, String languageCode) =>
    localizeDigits('$count', languageCode);

enum SizeUnit { bytes, kb, mb, gb }

/// A file size as a short number (one decimal at most, in the UI's digits) and its unit.
({String number, SizeUnit unit}) sizeParts(int bytes, String languageCode) {
  const step = 1024;
  var value = bytes.toDouble();
  var unit = SizeUnit.bytes;
  while (value >= step && unit != SizeUnit.gb) {
    value /= step;
    unit = SizeUnit.values[unit.index + 1];
  }
  final rounded = unit == SizeUnit.bytes
      ? '${value.round()}'
      : value.toStringAsFixed(1).replaceFirst(RegExp(r'\.0$'), '');
  return (number: localizeDigits(rounded, languageCode), unit: unit);
}
