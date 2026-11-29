import 'package:memories_core/memories_core.dart';
import 'package:test/test.dart';

MediaItem item(
  String id,
  DateTime takenAtUtc, {
  MediaType type = MediaType.photo,
}) => MediaItem(
  localId: id,
  sha256: id.padRight(64, '0'),
  size: 10,
  type: type,
  takenAt: takenAtUtc,
  originalFilename: '$id.jpg',
);

String sha(String id) => id.padRight(64, '0');

void main() {
  // Damascus is UTC+3 all year.
  final calculator = CoverageCalculator(
    toLocal: (utc) => utc.add(const Duration(hours: 3)),
  );

  final mon = item('a', DateTime.utc(2026, 11, 23, 10));
  final tue = item('b', DateTime.utc(2026, 11, 24, 10));
  final thu = item('c', DateTime.utc(2026, 11, 26, 10));
  final fri = item('d', DateTime.utc(2026, 11, 27, 10));
  final friVideo = item(
    'e',
    DateTime.utc(2026, 11, 27, 11),
    type: MediaType.video,
  );

  test('no items is all safe', () {
    expect(
      calculator.compute(items: const [], verifiedSha256: const {}),
      isA<AllSafe>(),
    );
  });

  test('everything verified is all safe with zero remaining', () {
    final result = calculator.compute(
      items: [mon, tue],
      verifiedSha256: {sha('a'), sha('b')},
    );
    expect(result, isA<AllSafe>());
    expect(result.remainingTotal, 0);
  });

  test('covered through the day before the earliest unverified item', () {
    final result = calculator.compute(
      items: [mon, tue, thu, fri, friVideo],
      verifiedSha256: {sha('a'), sha('b'), sha('c')},
    );
    expect(result, isA<CoveredThrough>());
    expect((result as CoveredThrough).day, DateTime(2026, 11, 26));
    expect(result.remainingPhotos, 1);
    expect(result.remainingVideos, 1);
  });

  test('a gap holds the date back even when newer items are verified', () {
    final result = calculator.compute(
      items: [mon, tue, thu, fri],
      verifiedSha256: {sha('a'), sha('c'), sha('d')},
    );
    expect((result as CoveredThrough).day, DateTime(2026, 11, 23));
    expect(result.remainingTotal, 1);
  });

  test('nothing verified means no verified backup', () {
    final result = calculator.compute(
      items: [mon, tue],
      verifiedSha256: const {},
    );
    expect(result, isA<NoVerifiedBackup>());
    expect(result.remainingPhotos, 2);
  });

  test(
    'earliest day unverified means no verified backup even if later ones are',
    () {
      final result = calculator.compute(
        items: [mon, tue],
        verifiedSha256: {sha('b')},
      );
      expect(result, isA<NoVerifiedBackup>());
    },
  );

  test('local day is used, not the UTC day', () {
    // 22:30 UTC on the 25th is 01:30 on the 26th in Damascus.
    final lateNight = item('f', DateTime.utc(2026, 11, 25, 22, 30));
    final result = calculator.compute(
      items: [mon, lateNight],
      verifiedSha256: {sha('a')},
    );
    expect((result as CoveredThrough).day, DateTime(2026, 11, 25));
  });

  test('month boundary', () {
    final oct31 = item('g', DateTime.utc(2026, 10, 31, 10));
    final nov1 = item('h', DateTime.utc(2026, 11, 1, 10));
    final result = calculator.compute(
      items: [oct31, nov1],
      verifiedSha256: {sha('g')},
    );
    expect((result as CoveredThrough).day, DateTime(2026, 10, 31));
  });
}
