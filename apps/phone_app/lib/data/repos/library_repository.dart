import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:memories_core/memories_core.dart';

import '/core/services/gallery/gallery_service.dart';
import '/core/services/hash_cache/hash_cache_service.dart';
import '/core/services/settings/album_filter.dart';
import '/data/models/app_failure.dart';
import '/data/models/app_response.dart';

/// The phone's library as the laptop sees it: one [MediaItem] per readable asset.
class ScannedLibrary {
  const ScannedLibrary({
    required this.items,
    required this.access,
    this.unreadablePhotos = 0,
    this.unreadableVideos = 0,
    this.excluded = 0,
    this.albumFilterActive = false,
  });

  final List<MediaItem> items;
  final GalleryAccess access;

  /// Assets the album choice leaves out. They are not hashed and not in [items].
  final int excluded;

  /// The scan followed an album choice that can leave assets out.
  final bool albumFilterActive;

  /// Assets the gallery listed but whose original file could not be read (deleted meanwhile,
  /// cloud-only, a platform error, …). They are left out of the inventory and carried into the
  /// coverage snapshot, so they can never be counted as safe.
  final int unreadablePhotos;
  final int unreadableVideos;

  int get unreadable => unreadablePhotos + unreadableVideos;

  bool get isLimited => access == GalleryAccess.limited;
}

/// A gallery asset with the hash a previous scan cached for it, if any (no file is read).
class PeekedAsset {
  const PeekedAsset({required this.asset, this.sha256, this.excluded = false});

  final GalleryAsset asset;

  /// The album choice leaves this asset out of backups.
  final bool excluded;

  /// Null when the asset is new or changed since the last scan.
  final String? sha256;
}

/// What the phone holds right now, without hashing anything.
class PhoneListing {
  const PhoneListing({required this.assets, required this.access});

  final List<PeekedAsset> assets;
  final GalleryAccess access;
}

abstract class LibraryRepository {
  /// Lists the gallery with the cached hashes only; never opens an original. Denied access gives
  /// an empty listing. The caller holds the run lock (the hash cache is opened and closed here).
  Future<AppResponse<PhoneListing>> peek();

  /// Lists photos and videos with their albums and hashes new or changed files.
  ///
  /// The caller holds the run lock: the hash cache is opened here and closed before returning,
  /// so a background isolate never finds it open.
  ///
  /// [isCancelled] is checked before each asset: a stopped run ends with
  /// [FailureKind.cancelled] without reading the remaining files.
  Future<AppResponse<ScannedLibrary>> scan({
    void Function(int done, int total)? onProgress,
    bool Function()? isCancelled,
  });

  /// The hashes of the files this phone already holds among those of [sizes] bytes, for a
  /// restore to skip them. Only assets whose reported size is in [sizes] (or unknown, 0) are
  /// hashed; any other asset cannot be a copy and is never opened. The backup album choice does
  /// not apply: a photo in a left-out album is still on the phone. [onProgress] counts the
  /// candidates only. Same lock contract as [scan].
  Future<AppResponse<Set<String>>> presentSha256({
    required Set<int> sizes,
    void Function(int done, int total)? onProgress,
    bool Function()? isCancelled,
  });

  /// The phone's albums with their sizes, for the album choice. Never opens an original.
  Future<AppResponse<List<GalleryAlbum>>> albums();

  /// Reads upload chunks from the gallery originals. One per run: it caches file handles.
  MediaSource createMediaSource();

  /// Records that [asset] (just restored) has [sha256], so the next scan does not re-hash it.
  /// Opens the hash cache if needed; call [closeCache] when the run ends.
  Future<void> remember(GalleryAsset asset, String sha256, int length);

  Future<void> closeCache();
}

class ImpLibraryRepository implements LibraryRepository {
  ImpLibraryRepository({
    required this._gallery,
    required this._hashCache,
    AlbumFilter Function()? albumFilter,
  }) : _albumFilter = albumFilter ?? (() => AlbumFilter.all);

  final GalleryService _gallery;
  final HashCacheService _hashCache;
  final AlbumFilter Function() _albumFilter;

  static const _cancelled = AppResponse<Never>.fail(
    AppFailure(FailureKind.cancelled),
  );

  /// The hash stays valid while the asset id, its modification time and its size stay the same.
  static String cacheKey(GalleryAsset asset) =>
      '${asset.id}|${asset.modifiedAtSeconds}|${asset.size}';

  @override
  MediaSource createMediaSource() => GalleryMediaSource(_gallery);

  @override
  Future<AppResponse<List<GalleryAlbum>>> albums() async {
    try {
      if (await _gallery.access() == GalleryAccess.denied) {
        return const AppResponse.fail(AppFailure(FailureKind.galleryDenied));
      }
      return AppResponse.ok(await _gallery.albums());
    } on Object catch (error) {
      return AppResponse.fail(AppFailure(FailureKind.unexpected, '$error'));
    }
  }

  @override
  Future<AppResponse<ScannedLibrary>> scan({
    void Function(int done, int total)? onProgress,
    bool Function()? isCancelled,
  }) async {
    try {
      final access = await _gallery.access();
      if (access == GalleryAccess.denied) {
        return const AppResponse.fail(AppFailure(FailureKind.galleryDenied));
      }
      await _hashCache.open();
      try {
        final filter = _albumFilter();
        final assets = await _gallery.assets();
        final albums = await _gallery.albumsByAssetId();
        final items = <MediaItem>[];
        var unreadablePhotos = 0;
        var unreadableVideos = 0;
        var excluded = 0;
        for (var i = 0; i < assets.length; i++) {
          if (isCancelled?.call() ?? false) return _cancelled;
          onProgress?.call(i, assets.length);
          final asset = assets[i];
          // Left out before hashing: an excluded album costs no reading at all.
          if (!filter.includes(albums[asset.id] ?? const [])) {
            excluded++;
            continue;
          }
          final hashed = await _hashOf(asset);
          if (hashed == null) {
            if (asset.kind == GalleryMediaKind.video) {
              unreadableVideos++;
            } else {
              unreadablePhotos++;
            }
            continue;
          }
          items.add(
            MediaItem(
              localId: asset.id,
              sha256: hashed.sha256,
              size: hashed.length,
              type: asset.kind == GalleryMediaKind.video
                  ? MediaType.video
                  : MediaType.photo,
              takenAt: asset.takenAt,
              originalFilename: asset.filename,
              albums: albums[asset.id] ?? const [],
            ),
          );
        }
        onProgress?.call(assets.length, assets.length);
        return AppResponse.ok(
          ScannedLibrary(
            items: items,
            access: access,
            unreadablePhotos: unreadablePhotos,
            unreadableVideos: unreadableVideos,
            excluded: excluded,
            albumFilterActive: filter.isActive,
          ),
        );
      } finally {
        await _hashCache.close();
      }
    } on Object catch (error) {
      return AppResponse.fail(AppFailure(FailureKind.unexpected, '$error'));
    }
  }

  @override
  Future<AppResponse<Set<String>>> presentSha256({
    required Set<int> sizes,
    void Function(int done, int total)? onProgress,
    bool Function()? isCancelled,
  }) async {
    try {
      if (await _gallery.access() == GalleryAccess.denied) {
        return const AppResponse.fail(AppFailure(FailureKind.galleryDenied));
      }
      await _hashCache.open();
      try {
        final candidates = [
          for (final asset in await _gallery.assets())
            if (asset.size == 0 || sizes.contains(asset.size)) asset,
        ];
        final present = <String>{};
        for (var i = 0; i < candidates.length; i++) {
          if (isCancelled?.call() ?? false) return _cancelled;
          onProgress?.call(i, candidates.length);
          final hashed = await _hashOf(candidates[i]);
          if (hashed != null) present.add(hashed.sha256);
        }
        onProgress?.call(candidates.length, candidates.length);
        return AppResponse.ok(present);
      } finally {
        await _hashCache.close();
      }
    } on Object catch (error) {
      return AppResponse.fail(AppFailure(FailureKind.unexpected, '$error'));
    }
  }

  @override
  Future<AppResponse<PhoneListing>> peek() async {
    try {
      final access = await _gallery.access();
      if (access == GalleryAccess.denied) {
        return AppResponse.ok(PhoneListing(assets: const [], access: access));
      }
      await _hashCache.open();
      try {
        final filter = _albumFilter();
        final assets = await _gallery.assets();
        final albums = filter.isActive
            ? await _gallery.albumsByAssetId()
            : const <String, List<String>>{};
        return AppResponse.ok(
          PhoneListing(
            access: access,
            assets: [
              for (final asset in assets)
                PeekedAsset(
                  asset: asset,
                  sha256: _parse(_hashCache.lookup(cacheKey(asset)))?.sha256,
                  excluded: !filter.includes(albums[asset.id] ?? const []),
                ),
            ],
          ),
        );
      } finally {
        await _hashCache.close();
      }
    } on Object catch (error) {
      return AppResponse.fail(AppFailure(FailureKind.unexpected, '$error'));
    }
  }

  @override
  Future<void> remember(GalleryAsset asset, String sha256, int length) async {
    try {
      await _hashCache.open();
      await _hashCache.put(asset.id, cacheKey(asset), '$sha256:$length');
    } on Object catch (error) {
      debugPrint('LibraryRepository: could not cache hash: $error');
    }
  }

  @override
  Future<void> closeCache() => _hashCache.close();

  Future<({String sha256, int length})?> _hashOf(GalleryAsset asset) async {
    final key = cacheKey(asset);
    final cached = _parse(_hashCache.lookup(key));
    if (cached != null) return cached;
    try {
      final file = await _gallery.originalFile(asset.id);
      if (file == null || !await file.exists()) return null;
      final length = await file.length();
      final sha = await sha256OfFile(file);
      await _hashCache.put(asset.id, key, '$sha:$length');
      return (sha256: sha, length: length);
    } on Object catch (error) {
      // One bad asset (iCloud-only original, PlatformException, file gone) must not fail the scan.
      debugPrint('LibraryRepository: cannot read ${asset.id}: $error');
      return null;
    }
  }

  static ({String sha256, int length})? _parse(String? value) {
    if (value == null) return null;
    final separator = value.indexOf(':');
    if (separator <= 0) return null;
    final length = int.tryParse(value.substring(separator + 1));
    if (length == null) return null;
    return (sha256: value.substring(0, separator), length: length);
  }
}

/// [MediaSource] over the gallery originals, opening each file once per run.
class GalleryMediaSource implements MediaSource {
  GalleryMediaSource(this._gallery);

  final GalleryService _gallery;
  final Map<String, File> _files = {};

  @override
  Future<List<int>> readChunk(MediaItem item, int offset, int length) async {
    final file =
        _files[item.localId] ??
        await _gallery.originalFile(item.localId) ??
        (throw FileSystemException('Asset is gone', item.localId));
    _files[item.localId] = file;
    final handle = await file.open();
    try {
      await handle.setPosition(offset);
      return await handle.read(length);
    } finally {
      await handle.close();
    }
  }
}
