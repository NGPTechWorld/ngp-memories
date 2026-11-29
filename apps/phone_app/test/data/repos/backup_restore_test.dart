import 'dart:io';
import 'dart:math';

import 'package:flutter_test/flutter_test.dart';
import 'package:memories_core/memories_core.dart';
import 'package:phone_app/core/services/cache/cache_keys.dart';
import 'package:phone_app/core/services/gallery/gallery_service.dart';
import 'package:phone_app/data/entity/backup_status_entity.dart';
import 'package:phone_app/data/enums/attempt_result.dart';
import 'package:phone_app/data/models/app_failure.dart';
import 'package:phone_app/data/repos/backup_repository.dart';
import 'package:phone_app/data/repos/laptop_repository.dart';
import 'package:phone_app/data/repos/library_repository.dart';
import 'package:phone_app/data/repos/pairing_repository.dart';
import 'package:phone_app/data/repos/restore_repository.dart';
import 'package:phone_app/data/repos/status_repository.dart';

import '../../support/fakes.dart';

/// One phone: its own gallery, hash cache, pairing and status folder, wired like AppBinding.
class Phone {
  Phone._(
    this.dir,
    this.gallery,
    this.pairing,
    this.status,
    this.backup,
    this.restore,
    this.hashCache,
    this.cache,
  );

  final Directory dir;
  final FakeGallery gallery;
  final ImpPairingRepository pairing;
  final ImpStatusRepository status;
  final ImpBackupRepository backup;
  final ImpRestoreRepository restore;
  final MemoryHashCache hashCache;
  final MemoryCacheService cache;

  static Future<Phone> create(String name, {List<Duration>? retries}) async {
    final dir = await Directory.systemTemp.createTemp('phone_$name');
    await Directory('${dir.path}/gallery').create();
    final gallery = FakeGallery(Directory('${dir.path}/gallery'));
    final hashCache = MemoryHashCache();
    final cache = MemoryCacheService();
    final pairing = ImpPairingRepository(
      cache: cache,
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
    final library = ImpLibraryRepository(
      gallery: gallery,
      hashCache: hashCache,
    );
    final delays = retries ?? const [Duration(milliseconds: 10)];
    final backup = ImpBackupRepository(
      library: library,
      laptop: laptop,
      status: status,
      engineFactory: (client, source) =>
          UploadEngine(client: client, source: source, retryDelays: delays),
      clock: () => DateTime.utc(2026, 11, 28, 18),
    );
    final restore = ImpRestoreRepository(
      laptop: laptop,
      library: library,
      gallery: gallery,
      status: status,
      tempDir: () async => Directory('${dir.path}/restore_tmp'),
      engineFactory: (client, sink, temp) => RestoreEngine(
        client: client,
        sink: sink,
        tempDir: temp,
        retryDelays: delays,
      ),
    );
    return Phone._(
      dir,
      gallery,
      pairing,
      status,
      backup,
      restore,
      hashCache,
      cache,
    );
  }

  Future<void> dispose() => dir.delete(recursive: true);
}

List<int> bytesOf(int length, int seed) {
  final random = Random(seed);
  return List<int>.generate(length, (_) => random.nextInt(256));
}

void main() {
  late TestLaptop laptop;
  late Phone phoneA;

  setUp(() async {
    laptop = await TestLaptop.start(name: 'Mohamad PC');
    phoneA = await Phone.create('Phone A');
    expect(
      (await phoneA.pairing.pairWithCode(laptop.payload().encode())).success,
      isTrue,
    );
  });
  tearDown(() async {
    await laptop.close();
    await phoneA.dispose();
  });

  group('backup', () {
    test('uploads everything, verifies it and says all safe', () async {
      phoneA.gallery.add(
        'p1',
        bytesOf(5000, 1),
        takenAt: DateTime.utc(2026, 11, 20),
        inAlbums: ['Wedding'],
      );
      phoneA.gallery.add(
        'p2',
        bytesOf(300, 2),
        takenAt: DateTime.utc(2026, 11, 22),
      );
      phoneA.gallery.add(
        'v1',
        bytesOf(9000, 3),
        kind: GalleryMediaKind.video,
        takenAt: DateTime.utc(2026, 11, 24),
      );

      final stages = <BackupStage>[];
      final sub = phoneA.backup.progress.listen((p) => stages.add(p.stage));
      final result = await phoneA.backup.run();
      await sub.cancel();

      expect(result.success, isTrue, reason: '${result.failure}');
      expect(result.data!.uploaded, 3);
      expect(result.data!.failed, 0);
      expect(result.data!.coverage!.kind, CoverageKind.allSafe);
      expect(
        stages,
        containsAllInOrder([
          BackupStage.scanning,
          BackupStage.connecting,
          BackupStage.uploading,
        ]),
      );
      expect(laptop.server.index.verifiedSha256, hasLength(3));

      final status = (await phoneA.status.read()).data!;
      expect(status.lastAttempt!.result, AttemptResult.completed);
      expect(status.lastAttempt!.at, DateTime.utc(2026, 11, 28, 18));
      expect(status.coverage!.kind, CoverageKind.allSafe);
    });

    test('a second run has nothing to send', () async {
      phoneA.gallery.add('p1', bytesOf(100, 1));
      await phoneA.backup.run();
      final again = await phoneA.backup.run();
      expect(again.data!.uploaded, 0);
      expect(again.data!.coverage!.kind, CoverageKind.allSafe);
    });

    test('limited access is never all safe', () async {
      phoneA.gallery.add('p1', bytesOf(100, 1));
      phoneA.gallery.accessState = GalleryAccess.limited;
      final result = await phoneA.backup.run();
      expect(result.data!.coverage!.kind, CoverageKind.allSafe);
      expect(result.data!.coverage!.limitedAccess, isTrue);
      final device = laptop.server.index.devices.single;
      expect(device.permissionLimited, isTrue);
    });

    test('full access is sent as permission_limited false', () async {
      phoneA.gallery.add('p1', bytesOf(100, 1));
      await phoneA.backup.run();
      final device = laptop.server.index.devices.single;
      expect(device.permissionLimited, isFalse);
    });

    test('laptop gone: records the attempt as laptop not found', () async {
      phoneA.gallery.add('p1', bytesOf(100, 1));
      await phoneA.pairing.updateAddress('127.0.0.1', 1);
      final result = await phoneA.backup.run();
      expect(result.failure!.kind, FailureKind.laptopNotFound);
      final status = (await phoneA.status.read()).data!;
      expect(status.lastAttempt!.result, AttemptResult.laptopNotFound);
      expect(status.lastSuccessAt, isNull);
    });

    test('an OS stop is recorded as interrupted', () async {
      phoneA.gallery.add('p1', bytesOf(100, 1));
      // The OS stops it once the run is under way (first progress event).
      final sub = phoneA.backup.progress.listen(
        (_) => phoneA.backup.interrupt(),
      );
      final result = await phoneA.backup.run();
      await sub.cancel();
      expect(result.failure!.kind, FailureKind.interrupted);
      expect(
        (await phoneA.status.read()).data!.lastAttempt!.result,
        AttemptResult.interrupted,
      );
      // The next run is not blocked and resumes normally.
      expect((await phoneA.backup.run()).success, isTrue, reason: 'next run');
    });

    test('denied photo access records the attempt', () async {
      phoneA.gallery.accessState = GalleryAccess.denied;
      final result = await phoneA.backup.run();
      expect(result.failure!.kind, FailureKind.galleryDenied);
      expect(
        (await phoneA.status.read()).data!.lastAttempt!.result,
        AttemptResult.galleryDenied,
      );
    });

    test('«إيقاف» during the scan stops before hashing the rest', () async {
      for (var i = 0; i < 6; i++) {
        phoneA.gallery.add('p$i', bytesOf(100 + i, i));
      }
      final sub = phoneA.backup.progress.listen((p) {
        if (p.stage == BackupStage.scanning && p.scanDone == 1) {
          phoneA.backup.cancel();
        }
      });
      final result = await phoneA.backup.run();
      await sub.cancel();

      expect(result.failure!.kind, FailureKind.cancelled);
      expect(phoneA.gallery.originalFileCalls, lessThan(6));
      expect(phoneA.hashCache.isOpen, isFalse);
      expect(await phoneA.status.currentRun(), isNull);
      // Stopped is not lost: the next backup runs and finishes.
      expect((await phoneA.backup.run()).success, isTrue);
    });

    test('a second run while one holds the lock is refused', () async {
      // Same real clock as phoneA's own repository: a fixed date makes the lock look stale (and
      // the test fail) once that date is more than three minutes in the past.
      final held = await ImpStatusRepository(
        () async => Directory('${phoneA.dir.path}/status'),
      ).acquireLock();
      expect(held, isNotNull);
      final result = await phoneA.backup.run();
      expect(result.failure!.kind, FailureKind.alreadyRunning);
      await held!.release();
    });

    test('an unknown token asks to pair again', () async {
      phoneA.gallery.add('p1', bytesOf(10, 1));
      await phoneA.cache.saveData(key: kDeviceToken, value: 'never-issued');
      final result = await phoneA.backup.run();
      expect(result.failure!.kind, FailureKind.notPaired);
      expect(result.failure!.needsPairing, isTrue);
      expect(
        (await phoneA.status.read()).data!.lastAttempt!.result,
        AttemptResult.needsPairing,
      );
    });
  });

  group('restore', () {
    test(
      '«إيقاف» while comparing with the phone stops before downloading',
      () async {
        for (var i = 0; i < 4; i++) {
          phoneA.gallery.add('p$i', bytesOf(2000, i));
        }
        expect((await phoneA.backup.run()).success, isTrue);

        final phoneB = await Phone.create('Phone B');
        addTearDown(phoneB.dispose);
        expect(
          (await phoneB.pairing.pairWithCode(
            laptop.payload().encode(),
          )).success,
          isTrue,
        );
        // Same sizes as the files to restore: every one is a candidate to compare.
        for (var i = 0; i < 4; i++) {
          phoneB.gallery.add('b$i', bytesOf(2000, 50 + i));
        }
        final source = (await phoneB.restore.loadSources()).data!.singleWhere(
          (s) => s.device.deviceName == 'Phone A',
        );
        final sub = phoneB.restore.checking.listen((check) {
          if (check.done == 1) phoneB.restore.cancel();
        });
        final result = await phoneB.restore.restore(source);
        await sub.cancel();

        expect(result.failure!.kind, FailureKind.cancelled);
        expect(phoneB.gallery.saved, isEmpty);
        expect(phoneB.gallery.originalFileCalls, lessThan(4));
        expect(phoneB.hashCache.isOpen, isFalse);
        expect(await phoneB.status.currentRun(), isNull);
        expect(phoneB.restore.isRunning, isFalse);
      },
    );

    test('newest item per localId', () {
      MediaItem item(String id, String sha) => MediaItem(
        localId: id,
        sha256: sha,
        size: 1,
        type: MediaType.photo,
        takenAt: DateTime.utc(2026),
        originalFilename: '$id.jpg',
      );
      final items = [
        LibraryItem(deviceId: 'A', item: item('1', 'old')),
        LibraryItem(deviceId: 'A', item: item('2', 'x')),
        LibraryItem(deviceId: 'B', item: item('1', 'b')),
        LibraryItem(deviceId: 'A', item: item('1', 'edited')),
      ];
      final latest = latestPerLocalId(items, 'A');
      expect(
        latest.map((i) => '${i.localId}:${i.sha256}'),
        unorderedEquals(['1:edited', '2:x']),
      );
    });

    test('a new phone gets every file back into its albums', () async {
      final p1 = bytesOf(4000, 1);
      final v1 = bytesOf(7000, 3);
      phoneA.gallery.add(
        'p1',
        p1,
        takenAt: DateTime.utc(2026, 11, 20),
        inAlbums: ['Wedding'],
      );
      phoneA.gallery.add(
        'v1',
        v1,
        kind: GalleryMediaKind.video,
        takenAt: DateTime.utc(2026, 11, 21),
      );
      // Edited later: same localId, new content. Only the edit comes back.
      expect((await phoneA.backup.run()).success, isTrue);
      final edited = bytesOf(4100, 9);
      phoneA.gallery.add(
        'p1',
        edited,
        takenAt: DateTime.utc(2026, 11, 20),
        inAlbums: ['Wedding'],
        modifiedAtSeconds: 2,
      );
      expect((await phoneA.backup.run()).success, isTrue);

      final phoneB = await Phone.create('Phone B');
      addTearDown(phoneB.dispose);
      expect(
        (await phoneB.pairing.pairWithCode(laptop.payload().encode())).success,
        isTrue,
      );
      final sources = (await phoneB.restore.loadSources()).data!;
      final source = sources.singleWhere(
        (s) => s.device.deviceName == 'Phone A',
      );
      expect(source.photos, 1);
      expect(source.videos, 1);

      final result = await phoneB.restore.restore(source);
      expect(result.success, isTrue, reason: '${result.failure}');
      expect(result.data!.restored, 2);

      final saved = phoneB.gallery.saved;
      expect(
        saved.map((s) => s.filename),
        unorderedEquals(['p1.jpg', 'v1.mp4']),
      );
      expect(saved.firstWhere((s) => s.filename == 'p1.jpg').albums, [
        'Wedding',
      ]);
      final restoredBytes = phoneB.gallery.allAssets
          .map(
            (a) => sha256OfBytes(phoneB.gallery.fileOf(a.id).readAsBytesSync()),
          )
          .toSet();
      expect(restoredBytes, {sha256OfBytes(edited), sha256OfBytes(v1)});

      // The restored files are in phone B's hash cache, so its first backup sends nothing and
      // counts them as verified.
      final firstBackup = await phoneB.backup.run();
      expect(firstBackup.data!.uploaded, 0);
      expect(firstBackup.data!.coverage!.kind, CoverageKind.allSafe);
      expect(phoneB.gallery.originalFileCalls, 0);

      // Every restored file was remembered (sizes matched), so B hashed nothing.
      expect(phoneB.hashCache.values, hasLength(2));

      // Restoring again downloads nothing.
      final again = await phoneB.restore.restore(source);
      expect(again.data!.restored, 0);
    });

    test(
      'files already on the new phone are found by size first, then hash',
      () async {
        final p1 = bytesOf(4000, 1);
        final v1 = bytesOf(7000, 3);
        phoneA.gallery.add('p1', p1);
        phoneA.gallery.add('v1', v1, kind: GalleryMediaKind.video);
        expect((await phoneA.backup.run()).success, isTrue);

        final phoneB = await Phone.create('Phone B');
        addTearDown(phoneB.dispose);
        await phoneB.pairing.pairWithCode(laptop.payload().encode());
        // B already holds p1 (another id) and many unrelated files of other sizes.
        phoneB.gallery.add('copy', p1);
        for (var i = 0; i < 20; i++) {
          phoneB.gallery.add('other$i', bytesOf(100 + i, i));
        }
        final checks = <RestoreCheckProgress>[];
        final sub = phoneB.restore.checking.listen(checks.add);
        addTearDown(sub.cancel);

        final source = (await phoneB.restore.loadSources()).data!.single;
        final result = await phoneB.restore.restore(source);

        expect(result.data!.restored, 1, reason: 'only v1 comes back');
        // Only the file whose size matched was read to compare.
        expect(phoneB.gallery.originalFileIds, ['copy']);
        await pumpEventQueue();
        expect(checks, isNotEmpty);
        expect(checks.last.done, checks.last.total);
        expect(checks.last.total, 1);
      },
    );

    test('a saved file of another size is hashed again, not trusted', () async {
      phoneA.gallery.add('p1', bytesOf(500, 1));
      expect((await phoneA.backup.run()).success, isTrue);
      final phoneB = await Phone.create('Phone B');
      addTearDown(phoneB.dispose);
      await phoneB.pairing.pairWithCode(laptop.payload().encode());
      phoneB.gallery.savedSizeOverride = 0;
      final source = (await phoneB.restore.loadSources()).data!.single;
      expect((await phoneB.restore.restore(source)).data!.restored, 1);
      expect(phoneB.hashCache.values, isEmpty);
      phoneB.gallery.savedSizeOverride = null;
      final backup = await phoneB.backup.run();
      expect(phoneB.gallery.originalFileCalls, greaterThan(0));
      expect(backup.data!.uploaded, 0);
    });

    test('restore with the laptop gone fails as not found', () async {
      final phoneB = await Phone.create('Phone B');
      addTearDown(phoneB.dispose);
      await phoneB.pairing.pairWithCode(laptop.payload().encode());
      await phoneB.pairing.updateAddress('127.0.0.1', 1);
      final result = await phoneB.restore.loadSources();
      expect(result.failure!.kind, FailureKind.laptopNotFound);
    });
  });
}
