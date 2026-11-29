import 'package:hive_ce/hive_ce.dart';

/// Remembers the SHA-256 of each gallery asset so a scan only hashes new or changed files.
///
/// Keys come from `LibraryRepository.cacheKey` (`localId|modifiedAt|size`); values are
/// `sha256:length`, the length of the bytes that were actually hashed.
///
/// Hive boxes are not safe to share between isolates, so the box is opened per run (while the
/// run lock is held) and closed when the run ends; it is never kept open across runs.
abstract class HashCacheService {
  Future<void> open();

  String? lookup(String key);

  /// Stores [value] under [key] and drops older keys of the same [localId] (earlier
  /// modification times or sizes), so the box does not grow with every edit.
  Future<void> put(String localId, String key, String value);

  Future<void> close();
}

class HiveHashCacheService implements HashCacheService {
  static const String boxName = 'asset_hashes';

  Box<String>? _box;

  /// localId → keys in the box, built once per open.
  Map<String, Set<String>> _keysByLocalId = {};

  static String _localIdOf(String key) {
    final separator = key.indexOf('|');
    return separator < 0 ? key : key.substring(0, separator);
  }

  @override
  Future<void> open() async {
    if (_box?.isOpen ?? false) return;
    final box = await Hive.openBox<String>(boxName);
    _box = box;
    _keysByLocalId = {};
    for (final key in box.keys.cast<String>()) {
      (_keysByLocalId[_localIdOf(key)] ??= {}).add(key);
    }
  }

  @override
  String? lookup(String key) => _box?.get(key);

  @override
  Future<void> put(String localId, String key, String value) async {
    await open();
    final box = _box!;
    final known = _keysByLocalId[localId] ??= {};
    final stale = known.where((k) => k != key).toList();
    if (stale.isNotEmpty) await box.deleteAll(stale);
    known
      ..removeAll(stale)
      ..add(key);
    await box.put(key, value);
  }

  @override
  Future<void> close() async {
    await _box?.close();
    _box = null;
    _keysByLocalId = {};
  }
}
