import 'dart:io';

import 'package:memories_core/memories_core.dart';
import 'package:memories_server/memories_server.dart';
import 'package:path/path.dart' as p;
import 'package:test/test.dart';

void main() {
  late Directory root;
  late LibraryLayout layout;

  setUp(() async {
    root = await Directory.systemTemp.createTemp('lifecycle');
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

  group('removeDevice', () {
    test('the token stops working, the library stays, across reopen', () async {
      final index = await LibraryIndex.open(layout);
      await index.putDevice(device);
      await index.setInventory('d1', [item]);

      final at = DateTime.utc(2026, 11, 28, 9);
      expect(await index.removeDevice('d1', at: at), isTrue);

      for (final view in [index, await LibraryIndex.open(layout)]) {
        expect(view.deviceByTokenSha256('tokenhash'), isNull);
        expect(view.devices, isEmpty, reason: 'devices lists active ones');
        expect(view.libraryOwners.single.deviceName, 'Phone A');
        expect(view.libraryOwners.single.removedAt, at);
        expect(view.libraryOwners.single.isRemoved, isTrue);
        expect(view.libraryFor('d1'), [item]);
      }
    });

    test('an unknown or already removed device returns false', () async {
      final index = await LibraryIndex.open(layout);
      expect(await index.removeDevice('nope'), isFalse);
      await index.putDevice(device);
      expect(await index.removeDevice('d1'), isTrue);
      expect(await index.removeDevice('d1'), isFalse);
    });

    test('albums.json keeps a removed device', () async {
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
      await index.removeDevice('d1');
      await index.writeAlbumsFile();
      expect(await readJson(layout.albumsFile), {
        'Phone A': {
          'Wedding': ['Phone A/2026/11/IMG.jpg'],
        },
      });
    });
  });

  group('recordSeen', () {
    test('updates memory at once and disk only when asked', () async {
      final index = await LibraryIndex.open(layout);
      await index.putDevice(device);
      final first = DateTime.utc(2026, 11, 28, 8);
      await index.recordSeen('d1', first);
      expect(index.deviceById('d1')!.lastSeenAt, first);
      expect(
        (await LibraryIndex.open(layout)).deviceById('d1')!.lastSeenAt,
        isNull,
      );

      final second = DateTime.utc(2026, 11, 28, 9);
      await index.recordSeen('d1', second, persist: true);
      expect(
        (await LibraryIndex.open(layout)).deviceById('d1')!.lastSeenAt,
        second,
      );
    });

    test('ignores unknown and removed devices', () async {
      final index = await LibraryIndex.open(layout);
      await index.recordSeen('nope', DateTime.utc(2026), persist: true);
      await index.putDevice(device);
      await index.removeDevice('d1');
      await index.recordSeen('d1', DateTime.utc(2027), persist: true);
      expect(index.deviceById('d1')!.lastSeenAt, isNull);
    });
  });

  group('writes for a removed device', () {
    test(
      'setInventory with requireActive refuses and writes nothing',
      () async {
        final index = await LibraryIndex.open(layout);
        await index.putDevice(device);
        await index.removeDevice('d1');
        expect(
          await index.setInventory('d1', [item], requireActive: true),
          isFalse,
        );
        expect(index.itemsFor('d1'), isEmpty);
        expect((await LibraryIndex.open(layout)).libraryFor('d1'), isEmpty);
        expect(
          await index.setInventory('nope', [item], requireActive: true),
          isFalse,
        );
      },
    );

    test(
      'putBlob with requireActiveDevice refuses and writes nothing',
      () async {
        final index = await LibraryIndex.open(layout);
        await index.putDevice(device);
        const blob = BlobRecord(
          sha256: 'bbbb',
          size: 3,
          state: BlobState.verified,
          relativePath: 'x',
        );
        expect(await index.putBlob(blob, requireActiveDevice: 'd1'), isTrue);
        await index.removeDevice('d1');
        const other = BlobRecord(
          sha256: 'cccc',
          size: 3,
          state: BlobState.verified,
          relativePath: 'y',
        );
        expect(await index.putBlob(other, requireActiveDevice: 'd1'), isFalse);
        expect(index.blob('cccc'), isNull);
        expect((await LibraryIndex.open(layout)).blob('cccc'), isNull);
      },
    );
  });

  group('corrupt index', () {
    Future<File> write(String relative, String text) async {
      final file = File('${layout.indexDir.path}/$relative');
      await file.parent.create(recursive: true);
      await file.writeAsString(text);
      return file;
    }

    Future<void> expectCorrupt(File file, String text) async {
      await expectLater(
        LibraryIndex.open(layout),
        throwsA(
          isA<IndexCorruptException>().having(
            (e) => p.canonicalize(e.file.path),
            'file',
            p.canonicalize(file.path),
          ),
        ),
      );
      expect(await file.readAsString(), text, reason: 'never deleted');
    }

    test('devices.json that is not JSON', () async {
      final file = await write('devices.json', '[{"device_id": ');
      await expectCorrupt(file, '[{"device_id": ');
    });

    test('devices.json with the wrong shape', () async {
      final file = await write('devices.json', '{"a": 1}');
      await expectCorrupt(file, '{"a": 1}');
    });

    test('blobs.json with a missing field', () async {
      final file = await write('blobs.json', '[{"sha256": "x"}]');
      await expectCorrupt(file, '[{"sha256": "x"}]');
    });

    test('an items file that is not JSON', () async {
      await write('devices.json', '[${_deviceJson()}]');
      final file = await write('items/d1.json', 'nope');
      await expectCorrupt(file, 'nope');
    });

    test('a library file that is not JSON', () async {
      await write('devices.json', '[${_deviceJson()}]');
      final file = await write('library/d1.json', '[');
      await expectCorrupt(file, '[');
    });

    test('the message names the file', () {
      final error = IndexCorruptException(File('x/devices.json'));
      expect(error.toString(), contains('devices.json'));
    });
  });
}

String _deviceJson() =>
    '{"device_id": "d1", "device_name": "A", "platform": "ios", '
    '"token_sha256": "t"}';
