import 'dart:io';
import 'dart:typed_data';

import 'package:photo_manager/photo_manager.dart';

import '/core/services/gallery/android_gallery_access.dart';
import '/core/services/gallery/gallery_service.dart';

/// [GalleryService] over `photo_manager`: MediaStore on Android, PhotoKit on iOS.
class PhotoManagerGalleryService implements GalleryService {
  static const int _pageSize = 500;

  /// Media location is requested so originals keep their GPS EXIF: a redacted copy would hash
  /// differently on every permission change and lose data on restore.
  static const _option = PermissionRequestOption(
    androidPermission: AndroidPermission(
      type: RequestType.common,
      mediaLocation: true,
    ),
  );

  static GalleryAccess _map(PermissionState state) => switch (state) {
    PermissionState.authorized => GalleryAccess.full,
    PermissionState.limited => GalleryAccess.limited,
    _ => GalleryAccess.denied,
  };

  /// On Android this is read without photo_manager, which needs an Activity for it and crashes in
  /// background runs (see [AndroidGalleryAccess]).
  @override
  Future<GalleryAccess> access() async => Platform.isAndroid
      ? const AndroidGalleryAccess().read()
      : _map(await PhotoManager.getPermissionState(requestOption: _option));

  @override
  Future<GalleryAccess> requestAccess() async =>
      _map(await PhotoManager.requestPermissionExtend(requestOption: _option));

  @override
  Future<void> openSettings() => PhotoManager.openSetting();

  @override
  Future<Uint8List?> thumbnail(String assetId, {int size = 200}) async {
    final entity = await AssetEntity.fromId(assetId);
    if (entity == null) return null;
    return entity.thumbnailDataWithSize(ThumbnailSize.square(size));
  }

  @override
  Future<List<GalleryAsset>> assets() async {
    final roots = await PhotoManager.getAssetPathList(onlyAll: true);
    if (roots.isEmpty) return const [];
    final result = <GalleryAsset>[];
    for (final entity in await _allAssets(roots.first)) {
      final asset = await _toGalleryAsset(entity);
      if (asset != null) result.add(asset);
    }
    return result;
  }

  @override
  Future<List<GalleryAlbum>> albums() async {
    final paths = await PhotoManager.getAssetPathList(hasAll: false);
    final counts = <String, int>{};
    for (final path in paths) {
      if (path.isAll || !_isUserAlbum(path)) continue;
      // Two Android folders can share a name; the filter matches by name, so they count as one.
      counts[path.name] = (counts[path.name] ?? 0) + await path.assetCountAsync;
    }
    return [
      for (final entry in counts.entries)
        GalleryAlbum(name: entry.key, count: entry.value),
    ]..sort((a, b) => b.count.compareTo(a.count));
  }

  @override
  Future<Map<String, List<String>>> albumsByAssetId() async {
    final paths = await PhotoManager.getAssetPathList(hasAll: false);
    final albums = <String, List<String>>{};
    for (final path in paths) {
      if (path.isAll || !_isUserAlbum(path)) continue;
      for (final entity in await _allAssets(path)) {
        (albums[entity.id] ??= <String>[]).add(path.name);
      }
    }
    return albums;
  }

  @override
  Future<int> countChangedSince(DateTime since) async {
    final until = DateTime.now().add(const Duration(days: 1));
    final window = DateTimeCond(min: since.toLocal(), max: until);
    final created = await PhotoManager.getAssetCount(
      filterOption: FilterOptionGroup(createTimeCond: window),
    );
    final modified = await PhotoManager.getAssetCount(
      filterOption: FilterOptionGroup(
        createTimeCond: DateTimeCond(
          min: DateTime.fromMillisecondsSinceEpoch(0),
          max: until,
          ignore: true,
        ),
        updateTimeCond: window,
      ),
    );
    return created + modified;
  }

  @override
  Future<File?> originalFile(String assetId) async {
    final entity = await AssetEntity.fromId(assetId);
    return entity?.originFile;
  }

  @override
  Future<GalleryAsset> save(
    File file, {
    required GalleryMediaKind kind,
    required String filename,
    required DateTime takenAt,
    required List<String> albums,
  }) async {
    final relativePath = Platform.isAndroid
        ? _androidRelativePath(albums)
        : null;
    final entity = kind == GalleryMediaKind.video
        ? await PhotoManager.editor.saveVideo(
            file,
            title: filename,
            relativePath: relativePath,
            creationDate: takenAt.toLocal(),
          )
        : await PhotoManager.editor.saveImageWithPath(
            file.path,
            title: filename,
            relativePath: relativePath,
            creationDate: takenAt.toLocal(),
          );
    if (Platform.isIOS) {
      for (final album in albums) {
        final target = await _iosAlbum(album);
        if (target != null) {
          await PhotoManager.editor.copyAssetToPath(
            asset: entity,
            pathEntity: target,
          );
        }
      }
    }
    final saved = await _toGalleryAsset(entity);
    if (saved == null) {
      throw FileSystemException('The gallery did not keep the file', filename);
    }
    return saved;
  }

  Future<List<AssetEntity>> _allAssets(AssetPathEntity path) async {
    final count = await path.assetCountAsync;
    final all = <AssetEntity>[];
    for (var start = 0; start < count; start += _pageSize) {
      final end = start + _pageSize < count ? start + _pageSize : count;
      all.addAll(await path.getAssetListRange(start: start, end: end));
    }
    return all;
  }

  /// On iOS only real albums count; smart albums (Recents, Screenshots…) are views, not albums.
  static bool _isUserAlbum(AssetPathEntity path) =>
      !Platform.isIOS ||
      path.albumTypeEx?.darwin?.type == PMDarwinAssetCollectionType.album;

  static String _androidRelativePath(List<String> albums) {
    final album = albums.isEmpty
        ? 'NGP Memories'
        : albums.first.replaceAll(RegExp(r'[\\/:*?"<>|]'), '_');
    // DCIM accepts photos and videos alike; the bucket name is the album on Android.
    return 'DCIM/$album';
  }

  /// User albums by name, listed once and kept while the service lives (one restore saves many
  /// files into the same few albums).
  Map<String, AssetPathEntity>? _iosAlbums;

  Future<AssetPathEntity?> _iosAlbum(String name) async {
    final albums = _iosAlbums ??= {
      for (final path in await PhotoManager.getAssetPathList(hasAll: false))
        if (_isUserAlbum(path)) path.name: path,
    };
    final known = albums[name];
    if (known != null) return known;
    final created = await PhotoManager.editor.darwin.createAlbum(name);
    if (created != null) albums[name] = created;
    return created;
  }

  static Future<GalleryAsset?> _toGalleryAsset(AssetEntity entity) async {
    final kind = switch (entity.type) {
      AssetType.image => GalleryMediaKind.photo,
      AssetType.video => GalleryMediaKind.video,
      _ => null,
    };
    if (kind == null) return null;
    final takenAt = entity.createDateTime.toUtc();
    final title = entity.title;
    return GalleryAsset(
      id: entity.id,
      kind: kind,
      takenAt: takenAt,
      modifiedAtSeconds: entity.modifiedDateSecond ?? 0,
      size: await entity.fileSize,
      filename: galleryFilename(
        title: title != null && title.isNotEmpty
            ? title
            : await entity.titleAsync,
        kind: kind,
        takenAt: takenAt,
        mimeType: entity.mimeType,
      ),
    );
  }
}
