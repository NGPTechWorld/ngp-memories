import 'package:memories_core/memories_core.dart';
import 'package:test/test.dart';

void main() {
  final item = MediaItem(
    localId: 'asset-1',
    sha256: 'a' * 64,
    size: 1234,
    type: MediaType.video,
    takenAt: DateTime.utc(2026, 11, 26, 18, 4),
    originalFilename: 'VID_0001.mp4',
    albums: const ['Wedding', 'Family'],
  );

  test('toMap uses snake_case keys and UTC ISO dates', () {
    expect(item.toMap(), {
      'local_id': 'asset-1',
      'sha256': 'a' * 64,
      'size': 1234,
      'type': 'video',
      'taken_at': '2026-11-26T18:04:00.000Z',
      'original_filename': 'VID_0001.mp4',
      'albums': ['Wedding', 'Family'],
    });
  });

  test('fromMap round-trips and keeps value equality', () {
    final copy = MediaItem.fromMap(item.toMap());
    expect(copy, item);
    expect(copy.takenAt.isUtc, isTrue);
  });

  test('fromMap converts a non-UTC date to UTC', () {
    final map = item.toMap()..['taken_at'] = '2026-11-26T21:04:00.000+03:00';
    expect(MediaItem.fromMap(map).takenAt, DateTime.utc(2026, 11, 26, 18, 4));
  });

  test('enums parse their names and reject unknown ones', () {
    expect(MediaType.fromName('photo'), MediaType.photo);
    expect(BlobState.fromName('verified'), BlobState.verified);
    expect(() => BlobState.fromName('nope'), throwsFormatException);
  });
}
