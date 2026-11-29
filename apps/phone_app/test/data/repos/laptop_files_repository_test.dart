import 'dart:io';
import 'dart:math';

import 'package:flutter_test/flutter_test.dart';
import 'package:memories_core/memories_core.dart';
import 'package:phone_app/core/services/gallery/gallery_service.dart';
import 'package:phone_app/core/services/settings/album_filter.dart';
import 'package:phone_app/data/entity/laptop_file_entity.dart';
import 'package:phone_app/data/models/app_failure.dart';
import 'package:phone_app/data/repos/backup_repository.dart';
import 'package:phone_app/data/repos/laptop_files_repository.dart';
import 'package:phone_app/data/repos/laptop_repository.dart';
import 'package:phone_app/data/repos/library_repository.dart';
import 'package:phone_app/data/repos/pairing_repository.dart';
import 'package:phone_app/data/repos/status_repository.dart';

import '../../support/fakes.dart';

/// One phone wired like AppBinding, with the screen's repository on top.
class _Phone {
  _Phone(
    this.dir,
    this.gallery,
    this.pairing,
    this.status,
    this.backup,
    this.files,
  );

  /// What the library repository reads as the album choice; tests change it.
  AlbumFilter albumFilter = AlbumFilter.all;

  final Directory dir;
  final FakeGallery gallery;
  final ImpPairingRepository pairing;
  final ImpStatusRepository status;
  final ImpBackupRepository backup;
  final ImpLaptopFilesRepository files;

  static Future<_Phone> create(String name) async {
    final dir = await Directory.systemTemp.createTemp('files_$name');
    await Directory('${dir.path}/gallery').create();
    final gallery = FakeGallery(Directory('${dir.path}/gallery'));
    final hashCache = MemoryHashCache();
    final pairing = ImpPairingRepository(
      cache: MemoryCacheService(),
      deviceName: () async => name,
      platform: 'android',
    );
    final status = ImpStatusRepository(
      () async => Directory('${dir.path}/status'),
    );
    final laptop = ImpLaptopRepository(
      pairing: pairing,
      discovery: FakeDiscovery(),
    );
    late final _Phone phone;
    final library = ImpLibraryRepository(
      gallery: gallery,
      hashCache: hashCache,
      albumFilter: () => phone.albumFilter,
    );
    final backup = ImpBackupRepository(
      library: library,
      laptop: laptop,
      status: status,
      engineFactory: (client, source) => UploadEngine(
        client: client,
        source: source,
        retryDelays: const [Duration(milliseconds: 10)],
      ),
    );
    final files = ImpLaptopFilesRepository(
      laptop: laptop,
      library: library,
      gallery: gallery,
      status: status,
      pairing: pairing,
    );
    return phone = _Phone(dir, gallery, pairing, status, backup, files);
  }

  Future<void> dispose() => dir.delete(recursive: true);
}

List<int> _bytes(int length, int seed) {
  final random = Random(seed);
  return List<int>.generate(length, (_) => random.nextInt(256));
}

void main() {
  late TestLaptop laptop;
  late _Phone phone;

  setUp(() async {
    laptop = await TestLaptop.start(name: 'Mohamad PC');
    phone = await _Phone.create('Phone A');
    final paired = await phone.pairing.pairWithCode(laptop.payload().encode());
    expect(paired.success, isTrue);
  });
  tearDown(() async {
    await laptop.close();
    await phone.dispose();
  });

  Map<String, LaptopFileEntity> byId(List<LaptopFileEntity> files) => {
    for (final file in files) file.localId: file,
  };

  test('verified, pending and laptop-only, for this phone only', () async {
    phone.gallery.add('p1', _bytes(500, 1), takenAt: DateTime.utc(2026, 10, 3));
    phone.gallery.add(
      'v1',
      _bytes(900, 2),
      kind: GalleryMediaKind.video,
      takenAt: DateTime.utc(2026, 11, 2),
    );
    phone.gallery.add('gone', _bytes(300, 3));
    expect((await phone.backup.run()).success, isTrue);

    // Another phone's files are on the laptop too; they are not shown here.
    final other = await _Phone.create('Phone B');
    addTearDown(other.dispose);
    await other.pairing.pairWithCode(laptop.payload().encode());
    other.gallery.add('b1', _bytes(400, 9));
    expect((await other.backup.run()).success, isTrue);

    phone.gallery.remove('gone');
    phone.gallery.add('new', _bytes(200, 4));

    final result = await phone.files.load();
    expect(result.success, isTrue, reason: '${result.failure}');
    final files = byId(result.data!.files);
    expect(files.keys, unorderedEquals(['p1', 'v1', 'gone', 'new']));
    expect(files['p1']!.status, LaptopFileStatus.verified);
    expect(files['p1']!.size, 500);
    expect(files['p1']!.filename, 'p1.jpg');
    expect(files['v1']!.type, MediaType.video);
    expect(files['v1']!.takenAt, DateTime.utc(2026, 11, 2));
    expect(files['gone']!.status, LaptopFileStatus.laptopOnly);
    expect(files['gone']!.onPhone, isFalse);
    expect(files['new']!.status, LaptopFileStatus.pending);
    expect(files['new']!.onPhone, isTrue);
    expect(result.data!.access, GalleryAccess.full);
  });

  test('an edited photo is pending until the next backup', () async {
    phone.gallery.add('p1', _bytes(500, 1));
    await phone.backup.run();
    phone.gallery.add('p1', _bytes(600, 7), modifiedAtSeconds: 9);
    final files = byId((await phone.files.load()).data!.files);
    expect(files, hasLength(1));
    expect(files['p1']!.status, LaptopFileStatus.pending);
    expect(files['p1']!.size, 600);
  });

  test(
    'limited access: files the app cannot see are not called gone',
    () async {
      phone.gallery.add('p1', _bytes(500, 1));
      phone.gallery.add('p2', _bytes(500, 2));
      await phone.backup.run();
      phone.gallery
        ..accessState = GalleryAccess.limited
        ..remove('p2');
      final result = await phone.files.load();
      final files = byId(result.data!.files);
      expect(files['p1']!.status, LaptopFileStatus.verified);
      expect(files['p2']!.status, LaptopFileStatus.savedNotVisible);
      expect(result.data!.access, GalleryAccess.limited);
    },
  );

  test('nothing backed up yet: only pending phone files', () async {
    phone.gallery.add('p1', _bytes(500, 1));
    final files = (await phone.files.load()).data!.files;
    expect(files.single.status, LaptopFileStatus.pending);
  });

  test('laptop gone is laptop not found', () async {
    await phone.pairing.updateAddress('127.0.0.1', 1);
    final result = await phone.files.load();
    expect(result.failure!.kind, FailureKind.laptopNotFound);
  });

  test('a running backup is not disturbed', () async {
    final lock = await phone.status.acquireLock();
    addTearDown(() => lock?.release());
    final result = await phone.files.load();
    expect(result.failure!.kind, FailureKind.alreadyRunning);
  });

  test(
    'album choice: left-out files are excluded, copies already verified stay so',
    () async {
      phone.gallery.add('saved', _bytes(500, 1), inAlbums: ['WhatsApp']);
      expect((await phone.backup.run()).success, isTrue);

      phone.albumFilter = const AlbumFilter(
        mode: AlbumFilterMode.except,
        albums: {'WhatsApp'},
      );
      phone.gallery.add('chat', _bytes(400, 2), inAlbums: ['WhatsApp']);
      phone.gallery.add('camera', _bytes(300, 3));
      expect((await phone.backup.run()).success, isTrue);

      final files = byId((await phone.files.load()).data!.files);
      expect(files['saved']!.status, LaptopFileStatus.verified);
      expect(files['chat']!.status, LaptopFileStatus.excluded);
      expect(files['chat']!.onPhone, isTrue);
      expect(files['camera']!.status, LaptopFileStatus.verified);

      final coverage = (await phone.status.read()).data!.coverage;
      expect(coverage!.albumFilterActive, isTrue);
      expect(coverage.remainingPhotos, 0);
    },
  );

  test('thumbnails come from the local gallery only', () async {
    phone.gallery.add('p1', _bytes(10, 1));
    final local = await phone.files.thumbnail('p1');
    expect(local.success, isTrue);
    expect(local.data, isNotNull);
    final missing = await phone.files.thumbnail('nope');
    expect(missing.data, isNull);
  });
}
