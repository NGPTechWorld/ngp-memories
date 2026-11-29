import 'dart:io';

import 'package:memories_core/memories_core.dart';
import 'package:path/path.dart' as p;

import '../storage/json_file.dart';
import '../storage/library_layout.dart';
import '../util/async_lock.dart';

/// Thrown by [LibraryIndex.open] when an index file cannot be read as an index. The file is left
/// untouched: the app shows it and lets the user retry; it is never deleted automatically.
class IndexCorruptException implements Exception {
  const IndexCorruptException(this.file, [this.cause]);

  final File file;
  final Object? cause;

  @override
  String toString() =>
      'IndexCorruptException: ${file.path} is not a valid index file';
}

class DeviceRecord {
  const DeviceRecord({
    required this.deviceId,
    required this.deviceName,
    required this.platform,
    required this.tokenSha256,
    this.lastSeenAt,
    this.removedAt,
    this.lastInventoryAt,
    this.permissionLimited,
  });

  factory DeviceRecord.fromMap(Map<String, Object?> map) => DeviceRecord(
    deviceId: map['device_id']! as String,
    deviceName: map['device_name']! as String,
    platform: map['platform']! as String,
    tokenSha256: map['token_sha256']! as String,
    lastSeenAt: _parseUtc(map['last_seen_at']),
    removedAt: _parseUtc(map['removed_at']),
    lastInventoryAt: _parseUtc(map['last_inventory_at']),
    permissionLimited: map['permission_limited'] as bool?,
  );

  final String deviceId;
  final String deviceName;
  final String platform;

  /// Only the hash of the bearer token is stored, never the token. Empty once removed.
  final String tokenSha256;

  /// Last authenticated request (UTC). Persisted on inventory only, so it may lag after a restart.
  final DateTime? lastSeenAt;

  /// When the laptop user removed the device (UTC). A removed device never authenticates, but its
  /// name and library stay so restore can still offer its files (decision 0003).
  final DateTime? removedAt;

  /// When the last `PUT /inventory` arrived (UTC); null when the phone never sent one. An empty
  /// inventory still sets it, so "nothing shared" and "never sent" stay apart.
  final DateTime? lastInventoryAt;

  /// From the last inventory: true when the phone only shares some photos, false when access is
  /// full, null when it did not say. Coverage only means "everything" when this is false.
  final bool? permissionLimited;

  bool get isRemoved => removedAt != null;

  DeviceRecord copyWith({
    String? tokenSha256,
    DateTime? lastSeenAt,
    DateTime? removedAt,
  }) => DeviceRecord(
    deviceId: deviceId,
    deviceName: deviceName,
    platform: platform,
    tokenSha256: tokenSha256 ?? this.tokenSha256,
    lastSeenAt: lastSeenAt ?? this.lastSeenAt,
    removedAt: removedAt ?? this.removedAt,
    lastInventoryAt: lastInventoryAt,
    permissionLimited: permissionLimited,
  );

  /// After an inventory: [permissionLimited] replaces the old value, null included.
  DeviceRecord withInventory({
    required DateTime at,
    required bool? permissionLimited,
  }) => DeviceRecord(
    deviceId: deviceId,
    deviceName: deviceName,
    platform: platform,
    tokenSha256: tokenSha256,
    lastSeenAt: lastSeenAt,
    removedAt: removedAt,
    lastInventoryAt: at.toUtc(),
    permissionLimited: permissionLimited,
  );

  DeviceInfo toInfo() => DeviceInfo(
    deviceId: deviceId,
    deviceName: deviceName,
    platform: platform,
  );

  Map<String, Object?> toMap() => {
    'device_id': deviceId,
    'device_name': deviceName,
    'platform': platform,
    'token_sha256': tokenSha256,
    if (lastSeenAt != null) 'last_seen_at': lastSeenAt!.toIso8601String(),
    if (removedAt != null) 'removed_at': removedAt!.toIso8601String(),
    if (lastInventoryAt != null)
      'last_inventory_at': lastInventoryAt!.toIso8601String(),
    if (permissionLimited != null) 'permission_limited': permissionLimited,
  };

  static DateTime? _parseUtc(Object? raw) =>
      raw == null ? null : DateTime.parse(raw as String).toUtc();
}

/// One cumulative-library entry: the item as last listed, and when (UTC; null when unknown, for
/// libraries written before the field existed).
class LibraryEntry {
  const LibraryEntry(this.item, this.lastSeenAt);

  factory LibraryEntry.fromMap(Map<String, Object?> map) => LibraryEntry(
    MediaItem.fromMap(map),
    map['last_seen_at'] == null
        ? null
        : DateTime.parse(map['last_seen_at']! as String).toUtc(),
  );

  final MediaItem item;
  final DateTime? lastSeenAt;

  Map<String, Object?> toMap() => {
    ...item.toMap(),
    if (lastSeenAt != null) 'last_seen_at': lastSeenAt!.toIso8601String(),
  };
}

/// A verified file in the library folder, as a device's cumulative library describes it. Read
/// only: for the laptop's own gallery.
class LibraryFile {
  const LibraryFile({
    required this.deviceId,
    required this.item,
    required this.relativePath,
    this.lastSeenAt,
  });

  final String deviceId;

  /// The newest-seen library entry for this blob: its filename, `takenAt` and albums.
  final MediaItem item;

  /// Posix-style, relative to the library root. Comes from the index: resolve it under the root
  /// and refuse anything that leaves it.
  final String relativePath;
  final DateTime? lastSeenAt;

  String get sha256 => item.sha256;
  MediaType get type => item.type;
  DateTime get takenAt => item.takenAt;
  List<String> get albums => item.albums;
  int get size => item.size;
}

class BlobRecord {
  const BlobRecord({
    required this.sha256,
    required this.size,
    required this.state,
    this.relativePath,
  });

  factory BlobRecord.fromMap(Map<String, Object?> map) => BlobRecord(
    sha256: map['sha256']! as String,
    size: map['size']! as int,
    state: BlobState.fromName(map['state']! as String),
    relativePath: map['relative_path'] as String?,
  );

  final String sha256;
  final int size;
  final BlobState state;
  final String? relativePath;

  Map<String, Object?> toMap() => {
    'sha256': sha256,
    'size': size,
    'state': state.name,
    'relative_path': relativePath,
  };
}

/// The laptop's record of devices, blobs and per-device inventories, kept in
/// memory and saved to JSON files on every change.
///
/// Every write (`put*`, `set*`, [writeAlbumsFile]) runs under one FIFO lock owned by the index, so
/// any caller (the HTTP API or the laptop app) gets whole-file read-modify-write without lost
/// updates. The lock is not re-entrant and is never held while calling out of the index, so no
/// write can wait on itself. Callers that need a multi-step sequence to be atomic relative to each
/// other (the API's reserve + rename + putBlob on verify) hold their own outer lock around it;
/// outer locks are always taken before this one, never inside it.
class LibraryIndex {
  LibraryIndex._(this._layout);

  final LibraryLayout _layout;
  final AsyncLock _writeLock = AsyncLock();
  final Map<String, DeviceRecord> _devices = {};
  final Map<String, BlobRecord> _blobs = {};
  final Map<String, List<MediaItem>> _items = {};

  /// Everything a device ever listed, keyed by [_libraryKey], in the order keys were last seen
  /// (most recently seen last). Only grows: a phone deletion never removes an entry (decision
  /// 0002).
  final Map<String, Map<String, LibraryEntry>> _library = {};

  File get _devicesFile => File(p.join(_layout.indexDir.path, 'devices.json'));
  File get _blobsFile => File(p.join(_layout.indexDir.path, 'blobs.json'));
  File _itemsFile(String deviceId) =>
      File(p.join(_layout.indexDir.path, 'items', '$deviceId.json'));
  File _libraryFile(String deviceId) =>
      File(p.join(_layout.indexDir.path, 'library', '$deviceId.json'));

  static String _libraryKey(MediaItem item) =>
      '${item.localId}\u0000${item.sha256}';

  /// [library] plus [items] seen at [at]: every listed key moves to the end with the latest
  /// metadata and [at], so the last entry for a `localId` is the version listed most recently
  /// (decision 0002). Unlisted keys keep their place.
  static Map<String, LibraryEntry> _merged(
    Map<String, LibraryEntry>? library,
    Iterable<MediaItem> items,
    DateTime? at,
  ) {
    final merged = {...?library};
    for (final item in items) {
      final key = _libraryKey(item);
      merged.remove(key);
      merged[key] = LibraryEntry(item, at);
    }
    return merged;
  }

  /// Reads [file] as a JSON list of maps and parses each one, or throws [IndexCorruptException].
  /// A missing file is an empty list. I/O errors (permissions, locked file) are rethrown as they
  /// are: they are not corruption.
  static Future<List<T>> _readRecords<T>(
    File file,
    T Function(Map<String, Object?> map) parse,
  ) async {
    try {
      final raw = await readJson(file) as List<Object?>? ?? const [];
      return [for (final entry in raw) parse(entry! as Map<String, Object?>)];
    } on FormatException catch (error) {
      throw IndexCorruptException(file, error);
    } on TypeError catch (error) {
      // Wrong shape: a cast or a `!` on a missing field.
      throw IndexCorruptException(file, error);
    }
  }

  /// Loads the index. Throws [IndexCorruptException] naming the first unreadable file; nothing is
  /// deleted or rewritten.
  static Future<LibraryIndex> open(LibraryLayout layout) async {
    final index = LibraryIndex._(layout);
    final devices = await _readRecords(
      index._devicesFile,
      DeviceRecord.fromMap,
    );
    for (final device in devices) {
      index._devices[device.deviceId] = device;
      final current = await _readRecords(
        index._itemsFile(device.deviceId),
        MediaItem.fromMap,
      );
      index._items[device.deviceId] = current;
      final library = {
        for (final entry in await _readRecords(
          index._libraryFile(device.deviceId),
          LibraryEntry.fromMap,
        ))
          _libraryKey(entry.item): entry,
      };
      // Adding the inventory's missing keys seeds indexes written before the library existed.
      // Known keys keep their order and time: the file already reflects the last inventory.
      for (final item in current) {
        library.putIfAbsent(
          _libraryKey(item),
          () => LibraryEntry(item, device.lastInventoryAt),
        );
      }
      index._library[device.deviceId] = library;
    }
    for (final blob in await _readRecords(
      index._blobsFile,
      BlobRecord.fromMap,
    )) {
      index._blobs[blob.sha256] = blob;
    }
    return index;
  }

  /// Paired devices that may still talk to the laptop.
  List<DeviceRecord> get devices =>
      List.unmodifiable(_devices.values.where((device) => !device.isRemoved));

  /// Every device whose files are in the library, removed ones included. Restore and albums.json
  /// read this (decision 0003).
  List<DeviceRecord> get libraryOwners => List.unmodifiable(_devices.values);

  DeviceRecord? deviceById(String id) => _devices[id];
  DeviceRecord? deviceByTokenSha256(String tokenSha256) {
    if (tokenSha256.isEmpty) return null;
    for (final device in _devices.values) {
      if (!device.isRemoved && device.tokenSha256 == tokenSha256) return device;
    }
    return null;
  }

  Future<void> putDevice(DeviceRecord device) =>
      _writeLock.synchronized(() => _putDevice(device));

  Future<void> _putDevice(DeviceRecord device) async {
    // Write first, commit to memory only once the file is on disk.
    final next = {..._devices, device.deviceId: device};
    await _writeDevices(next);
    _devices[device.deviceId] = device;
  }

  Future<void> _writeDevices(Map<String, DeviceRecord> devices) =>
      writeJsonAtomic(
        _devicesFile,
        devices.values.map((d) => d.toMap()).toList(),
      );

  /// Revokes [deviceId]: its token stops working at once. Its items, blobs and files stay, and
  /// restore keeps listing them under its name. False when unknown or already removed.
  Future<bool> removeDevice(String deviceId, {DateTime? at}) =>
      _writeLock.synchronized(() async {
        final device = _devices[deviceId];
        if (device == null || device.isRemoved) return false;
        await _putDevice(
          device.copyWith(
            tokenSha256: '',
            removedAt: (at ?? DateTime.now()).toUtc(),
          ),
        );
        return true;
      });

  /// Records an authenticated request from [deviceId]. Memory is updated at once (the UI reads
  /// it); the disk only when [persist] is set, so a ping does not rewrite devices.json. Losing the
  /// in-memory value on a crash only makes "last seen" older.
  Future<void> recordSeen(
    String deviceId,
    DateTime at, {
    bool persist = false,
  }) async {
    final device = _devices[deviceId];
    if (device == null || device.isRemoved) return;
    _devices[deviceId] = device.copyWith(lastSeenAt: at.toUtc());
    if (!persist) return;
    await _writeLock.synchronized(() async {
      if (_devices.containsKey(deviceId)) await _writeDevices(_devices);
    });
  }

  /// Completes once every write queued so far has finished.
  Future<void> idle() => _writeLock.synchronized(() async {});

  BlobRecord? blob(String sha256) => _blobs[sha256];

  /// With [requireActiveDevice], the write happens only if that device is still paired and not
  /// removed, checked under the write lock so a concurrent [removeDevice] cannot slip between
  /// the check and the write. Returns false (and writes nothing) when refused.
  Future<bool> putBlob(BlobRecord blob, {String? requireActiveDevice}) =>
      _writeLock.synchronized(() async {
        if (requireActiveDevice != null && !isActive(requireActiveDevice)) {
          return false;
        }
        await _putBlob(blob);
        return true;
      });

  /// True for a known device that was not removed.
  bool isActive(String deviceId) => !(_devices[deviceId]?.isRemoved ?? true);

  Future<void> _putBlob(BlobRecord blob) async {
    // Write first, commit to memory only once the file is on disk.
    final next = {..._blobs, blob.sha256: blob};
    await writeJsonAtomic(
      _blobsFile,
      next.values.map((b) => b.toMap()).toList(),
    );
    _blobs[blob.sha256] = blob;
  }

  Set<String> get verifiedSha256 => {
    for (final blob in _blobs.values)
      if (blob.state == BlobState.verified) blob.sha256,
  };

  List<MediaItem> itemsFor(String deviceId) =>
      List.unmodifiable(_items[deviceId] ?? const []);

  /// Every item [deviceId] has ever listed, including ones since deleted from the phone. Restore
  /// and albums.json read this, not [itemsFor].
  /// Oldest-seen first: the last item for a `localId` is the one listed most recently.
  List<MediaItem> libraryFor(String deviceId) => List.unmodifiable([
    for (final entry in _library[deviceId]?.values ?? const <LibraryEntry>[])
      entry.item,
  ]);

  /// [libraryFor] with when each entry was last listed.
  List<LibraryEntry> libraryEntriesFor(String deviceId) =>
      List.unmodifiable(_library[deviceId]?.values ?? const <LibraryEntry>[]);

  /// The files of [deviceId]'s library whose blob is verified and stored, newest seen first. A
  /// blob listed under several `localId`s (or versions) appears once, with its newest entry.
  List<LibraryFile> verifiedFilesFor(String deviceId) {
    final entries = _library[deviceId]?.values.toList() ?? const [];
    final seen = <String>{};
    return [
      for (final entry in entries.reversed)
        if (_blobs[entry.item.sha256] case final blob?
            when blob.state == BlobState.verified &&
                blob.relativePath != null &&
                seen.add(blob.sha256))
          LibraryFile(
            deviceId: deviceId,
            item: entry.item,
            relativePath: blob.relativePath!,
            lastSeenAt: entry.lastSeenAt,
          ),
    ];
  }

  /// Replaces the current inventory and merges it into the cumulative library.
  ///
  /// With [requireActive], nothing is written unless the device is still paired (checked under
  /// the write lock); returns false when refused.
  Future<bool> setInventory(
    String deviceId,
    List<MediaItem> items, {
    bool requireActive = false,
    bool? permissionLimited,
    DateTime? at,
  }) => _writeLock.synchronized(() async {
    if (requireActive && !isActive(deviceId)) return false;
    await _setInventory(
      deviceId,
      items,
      permissionLimited: permissionLimited,
      at: (at ?? DateTime.now()).toUtc(),
    );
    return true;
  });

  Future<void> _setInventory(
    String deviceId,
    List<MediaItem> items, {
    required bool? permissionLimited,
    required DateTime at,
  }) async {
    // Write first, commit to memory only once the files are on disk. The library goes first: if
    // a later write fails, the disk holds a superset, which is still correct. devices.json last:
    // it records when this inventory arrived (and the in-memory lastSeenAt with it).
    final library = _merged(_library[deviceId], items, at);
    await writeJsonAtomic(
      _libraryFile(deviceId),
      library.values.map((entry) => entry.toMap()).toList(),
    );
    await writeJsonAtomic(
      _itemsFile(deviceId),
      items.map((i) => i.toMap()).toList(),
    );
    final device = _devices[deviceId];
    final updated = device?.withInventory(
      at: at,
      permissionLimited: permissionLimited,
    );
    if (updated != null) await _writeDevices({..._devices, deviceId: updated});
    _library[deviceId] = library;
    _items[deviceId] = List.of(items);
    if (updated != null) _devices[deviceId] = updated;
  }

  /// `{deviceName: {albumName: [relativePath, …]}}` for verified items, so
  /// albums survive without the app.
  Future<void> writeAlbumsFile() => _writeLock.synchronized(_writeAlbumsFile);

  Future<void> _writeAlbumsFile() async {
    final albums = <String, Map<String, List<String>>>{};
    for (final device in _devices.values) {
      for (final item in libraryFor(device.deviceId)) {
        final blob = _blobs[item.sha256];
        if (blob == null ||
            blob.state != BlobState.verified ||
            blob.relativePath == null) {
          continue;
        }
        for (final album in item.albums) {
          ((albums[device.deviceName] ??= {})[album] ??= []).add(
            blob.relativePath!,
          );
        }
      }
    }
    await writeJsonAtomic(_layout.albumsFile, albums);
  }
}
