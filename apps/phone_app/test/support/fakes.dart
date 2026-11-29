import 'dart:io';
import 'dart:typed_data';

import 'package:memories_core/memories_core.dart';
import 'package:memories_server/memories_server.dart';
import 'package:phone_app/core/services/cache/cache_service.dart';
import 'package:phone_app/core/services/discovery/laptop_discovery.dart';
import 'package:phone_app/core/services/gallery/gallery_service.dart';
import 'package:phone_app/core/services/hash_cache/hash_cache_service.dart';

class MemoryCacheService extends CacheService {
  final Map<String, dynamic> values = {};
  bool failRemoves = false;

  @override
  Future<void> init() async {}

  @override
  Future<bool> saveData({required String key, required dynamic value}) async {
    values[key] = value;
    return true;
  }

  @override
  dynamic getData({required String key}) => values[key];

  @override
  Future<bool> removeData({required String key}) async {
    if (failRemoves) return false;
    values.remove(key);
    return true;
  }

  @override
  Future<bool> containsKey({required String key}) async =>
      values.containsKey(key);

  @override
  Future<bool> clearData() async {
    values.clear();
    return true;
  }
}

class MemoryHashCache implements HashCacheService {
  final Map<String, String> values = {};
  bool isOpen = false;
  int opens = 0;

  @override
  Future<void> open() async {
    if (!isOpen) opens++;
    isOpen = true;
  }

  @override
  String? lookup(String key) {
    if (!isOpen) throw StateError('hash cache read while closed');
    return values[key];
  }

  @override
  Future<void> put(String localId, String key, String value) async {
    if (!isOpen) throw StateError('hash cache written while closed');
    values.removeWhere((k, _) => k.startsWith('$localId|') && k != key);
    values[key] = value;
  }

  @override
  Future<void> close() async => isOpen = false;
}

class FakeDiscovery implements LaptopDiscovery {
  FakeDiscovery([this.laptops = const []]);

  List<DiscoveredLaptop> laptops;
  int calls = 0;

  @override
  Future<DiscoveredLaptop?> find(
    bool Function(DiscoveredLaptop laptop) matches, {
    Duration timeout = const Duration(seconds: 6),
  }) async {
    calls++;
    for (final laptop in laptops) {
      if (matches(laptop)) return laptop;
    }
    return null;
  }
}

/// A gallery backed by files in a temp folder.
class FakeGallery implements GalleryService {
  FakeGallery(this.root);

  final Directory root;
  GalleryAccess accessState = GalleryAccess.full;
  final Map<String, GalleryAsset> _assets = {};
  final Map<String, File> _files = {};
  final Map<String, List<String>> albumsById = {};
  final List<({String filename, List<String> albums, DateTime takenAt})> saved =
      [];
  int originalFileCalls = 0;

  /// Ids whose original was asked for, in order.
  final List<String> originalFileIds = [];
  int changedCount = 0;

  /// Makes [save] report another size, like a gallery that re-encodes or has not indexed yet.
  int? savedSizeOverride;
  DateTime? changedAskedSince;

  /// Asset ids whose original throws (a platform error) or comes back null.
  final Set<String> throwingIds = {};
  final Set<String> nullIds = {};
  var _nextId = 1000;

  List<GalleryAsset> get allAssets => _assets.values.toList();

  File fileOf(String id) => _files[id]!;

  GalleryAsset add(
    String id,
    List<int> bytes, {
    GalleryMediaKind kind = GalleryMediaKind.photo,
    DateTime? takenAt,
    List<String> inAlbums = const [],
    int modifiedAtSeconds = 1,
    int? reportedSize,
  }) {
    final file = File('${root.path}/$id.bin')..writeAsBytesSync(bytes);
    final asset = GalleryAsset(
      id: id,
      kind: kind,
      takenAt: (takenAt ?? DateTime.utc(2026, 11, 20)).toUtc(),
      modifiedAtSeconds: modifiedAtSeconds,
      size: reportedSize ?? bytes.length,
      filename: '$id.${kind == GalleryMediaKind.video ? 'mp4' : 'jpg'}',
    );
    _assets[id] = asset;
    _files[id] = file;
    if (inAlbums.isNotEmpty) albumsById[id] = [...inAlbums];
    return asset;
  }

  void remove(String id) {
    _assets.remove(id);
    _files.remove(id)?.deleteSync();
  }

  @override
  Future<GalleryAccess> access() async => accessState;

  @override
  Future<GalleryAccess> requestAccess() async => accessState;

  @override
  Future<void> openSettings() async {}

  @override
  Future<List<GalleryAsset>> assets() async => allAssets;

  int albumsByAssetIdCalls = 0;

  @override
  Future<List<GalleryAlbum>> albums() async {
    final counts = <String, int>{};
    for (final names in albumsById.values) {
      for (final name in names) {
        counts[name] = (counts[name] ?? 0) + 1;
      }
    }
    return [
      for (final entry in counts.entries)
        GalleryAlbum(name: entry.key, count: entry.value),
    ]..sort((a, b) => b.count.compareTo(a.count));
  }

  @override
  Future<Map<String, List<String>>> albumsByAssetId() async {
    albumsByAssetIdCalls++;
    return albumsById;
  }

  @override
  Future<int> countChangedSince(DateTime since) async {
    changedAskedSince = since;
    return changedCount;
  }

  @override
  Future<Uint8List?> thumbnail(String assetId, {int size = 200}) async {
    final file = _files[assetId];
    return file?.readAsBytes();
  }

  @override
  Future<File?> originalFile(String assetId) async {
    originalFileCalls++;
    originalFileIds.add(assetId);
    if (throwingIds.contains(assetId)) {
      throw Exception('PlatformException(iCloud original unavailable)');
    }
    if (nullIds.contains(assetId)) return null;
    return _files[assetId];
  }

  @override
  Future<GalleryAsset> save(
    File file, {
    required GalleryMediaKind kind,
    required String filename,
    required DateTime takenAt,
    required List<String> albums,
  }) async {
    final id = 'restored-${_nextId++}';
    final copy = await file.copy('${root.path}/$id.bin');
    final asset = GalleryAsset(
      id: id,
      kind: kind,
      takenAt: takenAt.toUtc(),
      modifiedAtSeconds: 5,
      size: savedSizeOverride ?? await copy.length(),
      filename: filename,
    );
    _assets[id] = asset;
    _files[id] = copy;
    if (albums.isNotEmpty) albumsById[id] = [...albums];
    saved.add((filename: filename, albums: albums, takenAt: takenAt));
    return asset;
  }
}

/// A real laptop server on localhost with its own temp library.
class TestLaptop {
  TestLaptop._(this.server, this.dir);

  final MemoriesServer server;
  final Directory dir;

  static Future<TestLaptop> start({
    String name = 'Laptop',
    Directory? configDir,
  }) async {
    final dir = await Directory.systemTemp.createTemp('phone_app_laptop');
    final server = await MemoriesServer.start(
      libraryRoot: Directory('${dir.path}/library'),
      configDir: configDir ?? Directory('${dir.path}/config'),
      laptopName: name,
      address: InternetAddress.loopbackIPv4,
    );
    return TestLaptop._(server, dir);
  }

  QrPayload payload() => server.pairingPayload(host: '127.0.0.1');

  Future<void> close() async {
    await server.close();
    await dir.delete(recursive: true);
  }
}
