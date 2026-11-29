import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:laptop_app/core/services/desktop/file_actions_service.dart';
import 'package:laptop_app/core/services/server/service_advertiser.dart';
import 'package:laptop_app/data/entity/laptop_settings.dart';
import 'package:laptop_app/data/models/app_failure.dart';
import 'package:laptop_app/data/repos/gallery_repository.dart';
import 'package:laptop_app/data/repos/server_repository.dart';
import 'package:memories_core/memories_core.dart';
import 'package:path/path.dart' as p;

class _NoAdvertiser implements ServiceAdvertiser {
  @override
  Future<void> start({
    required String name,
    required int port,
    required Map<String, String> attributes,
  }) async {}

  @override
  Future<void> stop() async {}
}

class _RecordingFileActions implements FileActionsService {
  final List<String> opened = [];
  final List<String> revealed = [];
  bool result = true;

  @override
  Future<bool> openFile(String path) async {
    opened.add(path);
    return result;
  }

  @override
  Future<bool> showInFolder(String path) async {
    revealed.add(path);
    return result;
  }
}

void main() {
  late Directory certificateDir;
  late Directory library;
  late ImpServerRepository server;
  late _RecordingFileActions actions;
  late ImpGalleryRepository gallery;

  setUpAll(() async {
    certificateDir = await Directory.systemTemp.createTemp('gallery_cert');
  });
  tearDownAll(() => certificateDir.delete(recursive: true));

  setUp(() async {
    library = await Directory.systemTemp.createTemp('gallery_lib');
    server = ImpServerRepository(
      certificateDir: certificateDir,
      advertiser: _NoAdvertiser(),
      bindAddress: InternetAddress.loopbackIPv4,
    );
    actions = _RecordingFileActions();
    gallery = ImpGalleryRepository(server: server, files: actions);
  });
  tearDown(() async {
    await server.stop();
    await library.delete(recursive: true);
  });

  LaptopSettings settings() => LaptopSettings(
    libraryPath: library.path,
    laptopName: 'Laptop',
    port: 0,
    languageCode: 'ar',
  );

  MediaItem itemFor(
    String id,
    List<int> bytes, {
    MediaType type = MediaType.photo,
    List<String> albums = const [],
  }) => MediaItem(
    localId: id,
    sha256: sha256OfBytes(bytes),
    size: bytes.length,
    type: type,
    takenAt: DateTime.utc(2026, 11, 20, 12),
    originalFilename: '$id.${type == MediaType.video ? 'mp4' : 'jpg'}',
    albums: albums,
  );

  /// Pairs a phone and backs up [files] (item → bytes); [pendingOnly] are listed, not sent.
  Future<void> backUp(
    Map<MediaItem, List<int>> files, {
    List<MediaItem> pendingOnly = const [],
  }) async {
    final code = server.createPairingCode('127.0.0.1').data!;
    final (client, _) = await MemoriesClient.pair(
      QrPayload.decode(code.payload),
      deviceName: 'Galaxy',
      platform: 'android',
    );
    await client.putInventory([...files.keys, ...pendingOnly]);
    for (final MapEntry(key: item, value: bytes) in files.entries) {
      final status = await client.uploadChunk(
        sha256: item.sha256,
        offset: 0,
        totalLength: bytes.length,
        bytes: bytes,
      );
      expect(status.state, BlobState.verified);
    }
    client.close();
  }

  test('not running is a failure, not a throw', () async {
    final result = await gallery.load();
    expect(result.success, isFalse);
    expect(result.failure!.code, FailureCode.serverNotRunning);
  });

  test('lists only verified files, resolved under the library root', () async {
    await server.start(settings());
    final photo = itemFor('photo', [1, 2, 3], albums: ['Trip']);
    final video = itemFor('video', [4, 5, 6, 7], type: MediaType.video);
    final pending = itemFor('pending', [9, 9]);
    await backUp(
      {
        photo: [1, 2, 3],
        video: [4, 5, 6, 7],
      },
      pendingOnly: [pending],
    );

    final result = await gallery.load();
    expect(result.success, isTrue);
    final device = result.data!.single;
    expect(device.deviceName, 'Galaxy');
    expect(device.isRemoved, isFalse);
    expect(device.items.map((i) => i.fileName).toSet(), {
      'photo.jpg',
      'video.mp4',
    });
    final first = device.items.firstWhere((i) => i.fileName == 'photo.jpg');
    expect(first.albums, ['Trip']);
    expect(first.size, 3);
    expect(first.takenAt, DateTime.utc(2026, 11, 20, 12));
    expect(first.lastSeenAt, isNotNull);
    expect(p.isWithin(library.path, first.absolutePath), isTrue);
    expect(await File(first.absolutePath).readAsBytes(), [1, 2, 3]);
    expect(
      device.items.firstWhere((i) => i.fileName == 'video.mp4').isVideo,
      isTrue,
    );

    await gallery.openInDefaultApp(first);
    await gallery.showInFolder(first);
    expect(actions.opened, [first.absolutePath]);
    expect(actions.revealed, [first.absolutePath]);
    actions.result = false;
    final failed = await gallery.openInDefaultApp(first);
    expect(failed.failure!.code, FailureCode.openFileFailed);
  });

  test('a removed phone keeps its files in the gallery', () async {
    await server.start(settings());
    await backUp({
      itemFor('photo', [1, 2, 3]): [1, 2, 3],
    });
    final id = server.devices().data!.single.deviceId;
    await server.removeDevice(id);
    final device = (await gallery.load()).data!.single;
    expect(device.isRemoved, isTrue);
    expect(device.items, hasLength(1));
  });

  test('an index path that leaves the library is never listed', () async {
    await server.start(settings());
    final good = itemFor('good', [1, 2, 3]);
    final evil = itemFor('evil', [4, 5, 6]);
    await backUp({
      good: [1, 2, 3],
      evil: [4, 5, 6],
    });
    await server.stop();

    // Tamper with the index the way a broken or hostile file would.
    final blobsFile = File(p.join(library.path, '.ngp', 'index', 'blobs.json'));
    final blobs = (jsonDecode(await blobsFile.readAsString()) as List)
        .cast<Map<String, Object?>>();
    for (final blob in blobs) {
      if (blob['sha256'] == evil.sha256) {
        blob['relative_path'] = '../outside/evil.jpg';
      }
    }
    await blobsFile.writeAsString(jsonEncode(blobs));
    await server.start(settings());

    final items = (await gallery.load()).data!.single.items;
    expect(items.map((i) => i.fileName), ['good.jpg']);
  });

  group('resolveUnder', () {
    final root = p.join(Directory.systemTemp.path, 'lib root');

    test('joins a posix relative path under the root', () {
      expect(
        ImpGalleryRepository.resolveUnder(root, 'Galaxy/2026/11/a b.jpg'),
        p.join(
          p.normalize(p.absolute(root)),
          'Galaxy',
          '2026',
          '11',
          'a b.jpg',
        ),
      );
    });

    test('refuses anything outside the root or inside .ngp', () {
      for (final bad in [
        '',
        '  ',
        '../x.jpg',
        'Galaxy/../../x.jpg',
        r'..\x.jpg',
        '/etc/passwd',
        r'C:\Windows\win.ini',
        r'\\server\share\x.jpg',
        '.ngp/index/devices.json',
        'Galaxy/../.ngp/albums.json',
        '.',
      ]) {
        expect(
          ImpGalleryRepository.resolveUnder(root, bad),
          isNull,
          reason: bad,
        );
      }
    });
  });
}
