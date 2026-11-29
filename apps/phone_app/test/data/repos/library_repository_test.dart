import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:memories_core/memories_core.dart';
import 'package:phone_app/core/services/gallery/gallery_service.dart';
import 'package:phone_app/core/services/settings/album_filter.dart';
import 'package:phone_app/data/models/app_failure.dart';
import 'package:phone_app/data/repos/library_repository.dart';

import '../../support/fakes.dart';

void main() {
  late Directory dir;
  late FakeGallery gallery;
  late MemoryHashCache cache;
  late ImpLibraryRepository repo;

  setUp(() async {
    dir = await Directory.systemTemp.createTemp('library');
    gallery = FakeGallery(dir);
    cache = MemoryHashCache();
    repo = ImpLibraryRepository(gallery: gallery, hashCache: cache);
  });
  tearDown(() => dir.delete(recursive: true));

  test('builds MediaItems with hashes, types, dates and albums', () async {
    gallery.add(
      'a',
      [1, 2, 3],
      takenAt: DateTime.utc(2026, 11, 20, 10),
      inAlbums: ['Wedding', 'Family'],
    );
    gallery.add('b', [4, 5], kind: GalleryMediaKind.video);

    final scan = (await repo.scan()).data!;
    expect(scan.items, hasLength(2));
    final a = scan.items.firstWhere((i) => i.localId == 'a');
    expect(a.sha256, sha256OfBytes([1, 2, 3]));
    expect(a.size, 3);
    expect(a.type, MediaType.photo);
    expect(a.takenAt, DateTime.utc(2026, 11, 20, 10));
    expect(a.albums, ['Wedding', 'Family']);
    expect(a.originalFilename, 'a.jpg');
    expect(
      scan.items.firstWhere((i) => i.localId == 'b').type,
      MediaType.video,
    );
    expect(scan.isLimited, isFalse);
  });

  test('a second scan reuses cached hashes and opens no file', () async {
    gallery.add('a', [1, 2, 3]);
    await repo.scan();
    final opened = gallery.originalFileCalls;
    final again = (await repo.scan()).data!;
    expect(gallery.originalFileCalls, opened);
    expect(again.items.single.sha256, sha256OfBytes([1, 2, 3]));
  });

  test('a modified asset is hashed again', () async {
    gallery.add('a', [1, 2, 3]);
    await repo.scan();
    gallery.add('a', [9, 9, 9], modifiedAtSeconds: 2);
    final again = (await repo.scan()).data!;
    expect(again.items.single.sha256, sha256OfBytes([9, 9, 9]));
  });

  test('an unreadable asset is left out and counted', () async {
    gallery.add('a', [1]);
    gallery.add('gone', [2]);
    gallery.fileOf('gone').deleteSync();
    final scan = (await repo.scan()).data!;
    expect(scan.items.map((i) => i.localId), ['a']);
    expect(scan.unreadable, 1);
  });

  test('a null or throwing original is counted, not fatal', () async {
    gallery.add('ok', [1]);
    gallery.add('icloud', [2]);
    gallery.add('gone', [3], kind: GalleryMediaKind.video);
    gallery.throwingIds.add('icloud');
    gallery.nullIds.add('gone');
    final result = await repo.scan();
    expect(result.success, isTrue);
    final scan = result.data!;
    expect(scan.items.map((i) => i.localId), ['ok']);
    expect(scan.unreadablePhotos, 1);
    expect(scan.unreadableVideos, 1);
  });

  test('the hash cache is closed after every scan', () async {
    gallery.add('a', [1]);
    await repo.scan();
    expect(cache.isOpen, isFalse);
    await repo.scan();
    expect(cache.opens, 2);
  });

  test('an edit replaces the cached key of the same asset', () async {
    gallery.add('a', [1, 2, 3]);
    await repo.scan();
    gallery.add('a', [4, 5], modifiedAtSeconds: 9);
    await repo.scan();
    expect(cache.values.keys, ['a|9|2']);
  });

  test('limited access is reported, denied access fails', () async {
    gallery.add('a', [1]);
    gallery.accessState = GalleryAccess.limited;
    expect((await repo.scan()).data!.isLimited, isTrue);
    gallery.accessState = GalleryAccess.denied;
    expect((await repo.scan()).failure!.kind, FailureKind.galleryDenied);
  });

  test('the media source reads chunks of the original file', () async {
    gallery.add('a', List<int>.generate(100, (i) => i));
    final item = (await repo.scan()).data!.items.single;
    final chunk = await repo.createMediaSource().readChunk(item, 10, 5);
    expect(chunk, [10, 11, 12, 13, 14]);
  });

  test('remember() makes a restored asset count without hashing', () async {
    final asset = gallery.add('r', [7, 7]);
    await repo.remember(asset, 'c' * 64, 2);
    await repo.closeCache();
    final scan = (await repo.scan()).data!;
    expect(scan.items.single.sha256, 'c' * 64);
    expect(gallery.originalFileCalls, 0);
  });

  group('album choice', () {
    late AlbumFilter filter;

    setUp(() {
      filter = AlbumFilter.all;
      repo = ImpLibraryRepository(
        gallery: gallery,
        hashCache: cache,
        albumFilter: () => filter,
      );
      gallery.add('camera', [1], inAlbums: ['Camera']);
      gallery.add('chat', [2], inAlbums: ['WhatsApp']);
      gallery.add('both', [3], inAlbums: ['Camera', 'WhatsApp']);
      gallery.add('loose', [4]);
    });

    test('only: chosen albums, nothing outside them is read', () async {
      filter = const AlbumFilter(
        mode: AlbumFilterMode.only,
        albums: {'Camera'},
      );
      final scan = (await repo.scan()).data!;
      expect(
        scan.items.map((i) => i.localId),
        unorderedEquals(['camera', 'both']),
      );
      expect(scan.excluded, 2);
      expect(scan.unreadable, 0);
      expect(scan.albumFilterActive, isTrue);
      expect(gallery.originalFileIds, unorderedEquals(['camera', 'both']));
    });

    test('except: an excluded album wins, assets in no album stay', () async {
      filter = const AlbumFilter(
        mode: AlbumFilterMode.except,
        albums: {'WhatsApp'},
      );
      final scan = (await repo.scan()).data!;
      expect(
        scan.items.map((i) => i.localId),
        unorderedEquals(['camera', 'loose']),
      );
      expect(scan.excluded, 2);
      expect(gallery.originalFileIds, isNot(contains('chat')));
      expect(gallery.originalFileIds, isNot(contains('both')));
    });

    test('all: everything, flag off', () async {
      final scan = (await repo.scan()).data!;
      expect(scan.items, hasLength(4));
      expect(scan.excluded, 0);
      expect(scan.albumFilterActive, isFalse);
    });

    test('peek marks excluded assets without reading them', () async {
      filter = const AlbumFilter(
        mode: AlbumFilterMode.except,
        albums: {'WhatsApp'},
      );
      final listing = (await repo.peek()).data!;
      final excluded = {
        for (final peeked in listing.assets) peeked.asset.id: peeked.excluded,
      };
      expect(excluded, {
        'camera': false,
        'chat': true,
        'both': true,
        'loose': false,
      });
      expect(gallery.originalFileCalls, 0);
    });

    test('albums lists names with counts, biggest first', () async {
      final albums = (await repo.albums()).data!;
      expect(albums.map((a) => (a.name, a.count)), [
        ('Camera', 2),
        ('WhatsApp', 2),
      ]);
    });

    test('albums with denied access is a gallery failure', () async {
      gallery.accessState = GalleryAccess.denied;
      final result = await repo.albums();
      expect(result.failure!.kind, FailureKind.galleryDenied);
    });
  });

  group('presentSha256 (restore preflight)', () {
    test('only files whose size matches are opened', () async {
      gallery.add('match', [1, 2, 3]);
      gallery.add('other', [4, 5]);
      gallery.add('big', [6, 6, 6, 6, 6]);

      final present = (await repo.presentSha256(sizes: {3})).data!;

      expect(present, {
        sha256OfBytes([1, 2, 3]),
      });
      expect(gallery.originalFileIds, ['match']);
    });

    test('ignores the backup album choice', () async {
      repo = ImpLibraryRepository(
        gallery: gallery,
        hashCache: cache,
        albumFilter: () => const AlbumFilter(
          mode: AlbumFilterMode.except,
          albums: {'WhatsApp'},
        ),
      );
      gallery.add('chat', [7, 7], inAlbums: ['WhatsApp']);

      final present = (await repo.presentSha256(sizes: {2})).data!;

      expect(present, {
        sha256OfBytes([7, 7]),
      });
    });

    test('an unknown size (0) is always hashed', () async {
      gallery.add('unknown', [8, 8, 8, 8], reportedSize: 0);

      final present = (await repo.presentSha256(sizes: {99})).data!;

      expect(present, {
        sha256OfBytes([8, 8, 8, 8]),
      });
    });

    test('reuses cached hashes and reports progress over candidates', () async {
      gallery.add('a', [1, 2, 3]);
      gallery.add('b', [3, 2, 1]);
      gallery.add('skip', [1]);
      await repo.presentSha256(sizes: {3});
      final opened = gallery.originalFileCalls;
      final progress = <(int, int)>[];

      final again = await repo.presentSha256(
        sizes: {3},
        onProgress: (done, total) => progress.add((done, total)),
      );

      expect(gallery.originalFileCalls, opened);
      expect(again.data, hasLength(2));
      expect(progress.last, (2, 2));
      expect(progress.every((p) => p.$2 == 2), isTrue);
    });

    test('denied access fails', () async {
      gallery.accessState = GalleryAccess.denied;
      final result = await repo.presentSha256(sizes: {1});
      expect(result.failure!.kind, FailureKind.galleryDenied);
    });
  });

  group('stopping', () {
    test('a scan stops before hashing the remaining assets', () async {
      for (var i = 0; i < 5; i++) {
        gallery.add('p$i', [i, i, i]);
      }
      var checks = 0;
      final result = await repo.scan(isCancelled: () => ++checks > 2);

      expect(result.failure!.kind, FailureKind.cancelled);
      expect(gallery.originalFileCalls, 2);
      expect(cache.isOpen, isFalse);
    });

    test('a restore check stops before hashing the remaining files', () async {
      for (var i = 0; i < 5; i++) {
        gallery.add('p$i', [i, i, i]);
      }
      var checks = 0;
      final result = await repo.presentSha256(
        sizes: {3},
        isCancelled: () => ++checks > 1,
      );

      expect(result.failure!.kind, FailureKind.cancelled);
      expect(gallery.originalFileCalls, 1);
      expect(cache.isOpen, isFalse);
    });
  });
}
