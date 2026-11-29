import 'dart:io';

import 'package:memories_core/memories_core.dart';
import 'package:memories_server/memories_server.dart';
import 'package:test/test.dart';

void main() {
  late Directory root;
  late LibraryLayout layout;

  setUp(() async {
    root = await Directory.systemTemp.createTemp('index');
    layout = LibraryLayout(root);
  });
  tearDown(() => root.delete(recursive: true));

  final item = MediaItem(
    localId: 'x',
    sha256: 'a' * 64,
    size: 3,
    type: MediaType.photo,
    takenAt: DateTime.utc(2026, 11, 26),
    originalFilename: 'IMG.jpg',
    albums: const ['Wedding'],
  );
  const device = DeviceRecord(
    deviceId: 'd1',
    deviceName: 'Phone A',
    platform: 'android',
    tokenSha256: 'tokenhash',
  );

  test('starts empty', () async {
    final index = await LibraryIndex.open(layout);
    expect(index.devices, isEmpty);
    expect(index.blob('a' * 64), isNull);
    expect(index.itemsFor('d1'), isEmpty);
  });

  test('persists devices, blobs and inventories across reopen', () async {
    final index = await LibraryIndex.open(layout);
    await index.putDevice(device);
    await index.setInventory('d1', [item]);
    await index.putBlob(
      const BlobRecord(
        sha256: 'aaaa',
        size: 3,
        state: BlobState.verified,
        relativePath: 'Phone A/2026/11/IMG.jpg',
      ),
    );

    final reopened = await LibraryIndex.open(layout);
    expect(reopened.deviceByTokenSha256('tokenhash')!.deviceName, 'Phone A');
    expect(reopened.deviceById('d1')!.platform, 'android');
    expect(reopened.itemsFor('d1'), [item]);
    expect(reopened.blob('aaaa')!.relativePath, 'Phone A/2026/11/IMG.jpg');
    expect(reopened.verifiedSha256, {'aaaa'});
  });

  test('albums.json groups verified items by device and album', () async {
    final index = await LibraryIndex.open(layout);
    await index.putDevice(device);
    await index.setInventory('d1', [item]);
    await index.putBlob(
      BlobRecord(
        sha256: item.sha256,
        size: 3,
        state: BlobState.verified,
        relativePath: 'Phone A/2026/11/IMG.jpg',
      ),
    );
    await index.writeAlbumsFile();
    expect(await readJson(layout.albumsFile), {
      'Phone A': {
        'Wedding': ['Phone A/2026/11/IMG.jpg'],
      },
    });
  });

  test('writeJsonAtomic leaves no temp file behind', () async {
    final file = File('${root.path}/x.json');
    await writeJsonAtomic(file, {'a': 1});
    await writeJsonAtomic(file, {'a': 2});
    expect(await readJson(file), {'a': 2});
    expect(
      root.listSync().map((e) => e.path),
      isNot(contains(endsWith('.tmp'))),
    );
  });

  test('a failed write leaves memory unchanged', () async {
    final index = await LibraryIndex.open(layout);
    await index.putDevice(device);
    await index.setInventory('d1', [item]);
    const before = BlobRecord(
      sha256: 'aaaa',
      size: 3,
      state: BlobState.corrupt,
    );
    await index.putBlob(before);
    await Directory('${layout.indexDir.path}/blobs.json.tmp').create();
    await expectLater(
      index.putBlob(
        const BlobRecord(
          sha256: 'aaaa',
          size: 3,
          state: BlobState.verified,
          relativePath: 'x',
        ),
      ),
      throwsA(isA<FileSystemException>()),
    );
    expect(index.blob('aaaa')!.state, BlobState.corrupt);
    expect(index.verifiedSha256, isEmpty);

    await Directory('${layout.indexDir.path}/devices.json.tmp').create();
    await expectLater(
      index.putDevice(
        const DeviceRecord(
          deviceId: 'd2',
          deviceName: 'B',
          platform: 'ios',
          tokenSha256: 't',
        ),
      ),
      throwsA(isA<FileSystemException>()),
    );
    expect(index.deviceById('d2'), isNull);

    await Directory('${layout.indexDir.path}/items/d1.json.tmp').create();
    await expectLater(
      index.setInventory('d1', const []),
      throwsA(isA<FileSystemException>()),
    );
    expect(index.itemsFor('d1'), [item]);
  });

  group('cumulative library', () {
    MediaItem photo(String id, String sha, {List<String> albums = const []}) =>
        MediaItem(
          localId: id,
          sha256: sha,
          size: 3,
          type: MediaType.photo,
          takenAt: DateTime.utc(2026, 11, 26),
          originalFilename: '$id.jpg',
          albums: albums,
        );

    test(
      'only grows when the inventory shrinks, and survives reopen',
      () async {
        final a = photo('a', 'a' * 64);
        final b = photo('b', 'b' * 64);
        final index = await LibraryIndex.open(layout);
        await index.putDevice(device);
        await index.setInventory('d1', [a, b]);
        await index.setInventory('d1', [b]);
        expect(index.itemsFor('d1'), [b]);
        expect(index.libraryFor('d1'), unorderedEquals([a, b]));

        final reopened = await LibraryIndex.open(layout);
        expect(reopened.itemsFor('d1'), [b]);
        expect(reopened.libraryFor('d1'), unorderedEquals([a, b]));
      },
    );

    test('updates albums and filename of a known localId + sha256', () async {
      final index = await LibraryIndex.open(layout);
      await index.putDevice(device);
      await index.setInventory('d1', [
        photo('a', 'a' * 64, albums: ['Old']),
      ]);
      final renamed = MediaItem(
        localId: 'a',
        sha256: 'a' * 64,
        size: 3,
        type: MediaType.photo,
        takenAt: DateTime.utc(2026, 11, 27),
        originalFilename: 'renamed.jpg',
        albums: const ['New'],
      );
      await index.setInventory('d1', [renamed]);
      expect(index.libraryFor('d1'), [renamed]);
    });

    test('the same localId with a new sha256 keeps both entries', () async {
      final index = await LibraryIndex.open(layout);
      await index.putDevice(device);
      await index.setInventory('d1', [photo('a', 'a' * 64)]);
      await index.setInventory('d1', [photo('a', 'c' * 64)]);
      expect(index.libraryFor('d1').map((i) => i.sha256), {'a' * 64, 'c' * 64});
    });

    test('a key seen again moves to the end: edit A→B, revert B→A, A is '
        'newest', () async {
      final index = await LibraryIndex.open(layout);
      await index.putDevice(device);
      final a = photo('x', 'a' * 64);
      final b = photo('x', 'b' * 64);
      final t1 = DateTime.utc(2026, 11, 1);
      final t2 = DateTime.utc(2026, 11, 2);
      final t3 = DateTime.utc(2026, 11, 3);
      await index.setInventory('d1', [a], at: t1);
      await index.setInventory('d1', [b], at: t2);
      expect(index.libraryFor('d1'), [a, b]);
      await index.setInventory('d1', [a], at: t3);
      expect(index.libraryFor('d1'), [b, a]);
      expect(index.libraryEntriesFor('d1').map((e) => (e.item, e.lastSeenAt)), [
        (b, t2),
        (a, t3),
      ]);

      final reopened = await LibraryIndex.open(layout);
      expect(reopened.libraryFor('d1'), [b, a]);
      expect(reopened.libraryEntriesFor('d1').map((e) => e.lastSeenAt), [
        t2,
        t3,
      ]);
    });

    test('an old library file without last_seen_at reads as unknown', () async {
      final index = await LibraryIndex.open(layout);
      await index.putDevice(device);
      final a = photo('a', 'a' * 64);
      await index.setInventory('d1', [a], at: DateTime.utc(2026, 11, 1));
      await writeJsonAtomic(File('${layout.indexDir.path}/library/d1.json'), [
        a.toMap(),
      ]);
      final reopened = await LibraryIndex.open(layout);
      expect(reopened.libraryFor('d1'), [a]);
      expect(reopened.libraryEntriesFor('d1').single.lastSeenAt, isNull);
    });

    test('verifiedFilesFor: verified blobs on disk only, one per blob, newest '
        'seen first', () async {
      final index = await LibraryIndex.open(layout);
      await index.putDevice(device);
      final a = photo('x', 'a' * 64, albums: ['Trip']);
      final b = photo('y', 'b' * 64);
      final pending = photo('z', 'c' * 64);
      final noPath = photo('w', 'd' * 64);
      final t1 = DateTime.utc(2026, 11, 1);
      final t2 = DateTime.utc(2026, 11, 2);
      await index.setInventory('d1', [a, b, pending, noPath], at: t1);
      // `a` again under another localId (a duplicate on the phone), seen later.
      final aCopy = photo('x2', 'a' * 64, albums: ['Copy']);
      await index.setInventory('d1', [aCopy, b], at: t2);
      for (final (sha, state, path) in [
        ('a' * 64, BlobState.verified, 'Phone A/2026/11/x.jpg'),
        ('b' * 64, BlobState.verified, 'Phone A/2026/11/y.jpg'),
        ('c' * 64, BlobState.receiving, 'Phone A/2026/11/z.jpg'),
        ('d' * 64, BlobState.verified, null),
      ]) {
        await index.putBlob(
          BlobRecord(sha256: sha, size: 3, state: state, relativePath: path),
        );
      }
      final files = index.verifiedFilesFor('d1');
      expect(files.map((f) => f.relativePath), [
        'Phone A/2026/11/y.jpg',
        'Phone A/2026/11/x.jpg',
      ]);
      expect(files.last.item, aCopy);
      expect(files.last.lastSeenAt, t2);
      expect(files.first.deviceId, 'd1');
      expect(files.first.size, 3);
      expect(index.verifiedFilesFor('unknown'), isEmpty);
    });

    test('is written to index/library/<deviceId>.json', () async {
      final index = await LibraryIndex.open(layout);
      await index.putDevice(device);
      await index.setInventory('d1', [photo('a', 'a' * 64)]);
      expect(
        File('${layout.indexDir.path}/library/d1.json').existsSync(),
        isTrue,
      );
    });

    test('a failed library write leaves memory unchanged', () async {
      final index = await LibraryIndex.open(layout);
      await index.putDevice(device);
      final a = photo('a', 'a' * 64);
      await index.setInventory('d1', [a]);
      await Directory('${layout.indexDir.path}/library/d1.json.tmp').create();
      await expectLater(
        index.setInventory('d1', [photo('b', 'b' * 64)]),
        throwsA(isA<FileSystemException>()),
      );
      expect(index.itemsFor('d1'), [a]);
      expect(index.libraryFor('d1'), [a]);
    });

    test('an index without library files starts from the inventory', () async {
      final index = await LibraryIndex.open(layout);
      await index.putDevice(device);
      final a = photo('a', 'a' * 64);
      await index.setInventory('d1', [a]);
      await File('${layout.indexDir.path}/library/d1.json').delete();
      final reopened = await LibraryIndex.open(layout);
      expect(reopened.libraryFor('d1'), [a]);
    });

    test('albums.json keeps items the phone no longer lists', () async {
      final a = photo('a', 'a' * 64, albums: ['Wedding']);
      final index = await LibraryIndex.open(layout);
      await index.putDevice(device);
      await index.setInventory('d1', [a]);
      await index.putBlob(
        BlobRecord(
          sha256: a.sha256,
          size: 3,
          state: BlobState.verified,
          relativePath: 'Phone A/2026/11/a.jpg',
        ),
      );
      await index.setInventory('d1', const []);
      await index.writeAlbumsFile();
      expect(await readJson(layout.albumsFile), {
        'Phone A': {
          'Wedding': ['Phone A/2026/11/a.jpg'],
        },
      });
    });
  });

  test('concurrent writes from any caller are serialised', () async {
    final index = await LibraryIndex.open(layout);
    await Future.wait([
      for (var i = 0; i < 20; i++)
        index.putBlob(
          BlobRecord(
            sha256: i.toRadixString(16).padLeft(64, '0'),
            size: i,
            state: BlobState.corrupt,
          ),
        ),
      index.putDevice(device),
      index.setInventory('d1', [item]),
    ]);
    final reopened = await LibraryIndex.open(layout);
    for (var i = 0; i < 20; i++) {
      expect(reopened.blob(i.toRadixString(16).padLeft(64, '0')), isNotNull);
    }
    expect(reopened.deviceById('d1'), isNotNull);
    expect(reopened.itemsFor('d1'), [item]);
  });
}
