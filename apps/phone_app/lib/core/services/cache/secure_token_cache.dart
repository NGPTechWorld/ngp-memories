import 'package:flutter/foundation.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:get_storage/get_storage.dart';

import 'cache_keys.dart';
import 'cache_service.dart';

/// Pairing keys — the only ones kept in secure storage.
///
/// Preferences (language, backup mode…) stay in `GetStorage`: every secure read
/// crosses the platform channel, and nothing in the preferences is worth that.
/// The whole pairing record is secret together: the token opens the laptop, and
/// the pinned certificate hash decides which laptop the phone trusts.
const Set<String> kSecretKeys = <String>{
  kDeviceId,
  kDeviceToken,
  kLaptopName,
  kCertSha256,
  kLaptopHost,
  kLaptopPort,
};

/// One-time migration: moves each of [keys] from the plain store into secure
/// storage, then **always removes it from the plain store** — a copy left in
/// the plain file keeps the leak no matter what is written on top.
///
/// If the secure write fails the original is kept, so a Keystore hiccup never
/// signs the user out; the migration retries on the next launch.
///
/// The stores are injected so it can be tested without a platform channel.
Future<void> migrateSecretsToSecureStorage({
  required Iterable<String> keys,
  required dynamic Function(String key) readLegacy,
  required Future<void> Function(String key) removeLegacy,
  required Map<String, String> secrets,
  required Future<void> Function(String key, String value) writeSecure,
}) async {
  for (final key in keys) {
    final legacy = readLegacy(key);
    if (legacy == null) continue;

    final value = legacy.toString();
    if (value.isNotEmpty && !secrets.containsKey(key)) {
      try {
        await writeSecure(key, value);
        secrets[key] = value;
      } catch (e) {
        debugPrint('SecureTokenCache: could not migrate $key → $e');
        continue; // Keep the original; retried on the next launch.
      }
    }

    await removeLegacy(key);
  }
}

/// [CacheService] backed by two stores: preferences in `GetStorage`, auth
/// pairing data in `flutter_secure_storage` (Keystore on Android, Keychain on iOS).
///
/// **Why an in-memory mirror:** the app reads the pairing synchronously (to pick
/// the start route, to build a `MemoriesClient`), while secure storage is async
/// by nature. So only [kSecretKeys] are loaded into
/// memory once in [init] and read from there; every write goes to both the
/// encrypted store and the mirror, so neither falls behind.
class SecureTokenCache extends CacheService {
  /// iOS: readable after the first unlock (background runs start while the phone is locked)
  /// and never migrated to another device by a backup.
  static const FlutterSecureStorage _secure = FlutterSecureStorage(
    iOptions: IOSOptions(
      accessibility: KeychainAccessibility.first_unlock_this_device,
    ),
  );

  /// Mirror of [kSecretKeys] only. No preference key ever lands here.
  static final Map<String, String> _secrets = <String, String>{};

  late final GetStorage _box;

  @override
  Future<void> init() async {
    await GetStorage.init();
    _box = GetStorage();

    for (final key in kSecretKeys) {
      try {
        final value = await _secure.read(key: key);
        if (value != null && value.isNotEmpty) _secrets[key] = value;
      } catch (e) {
        debugPrint('SecureTokenCache: could not read $key → $e');
      }
    }

    await migrateSecretsToSecureStorage(
      keys: kSecretKeys,
      readLegacy: (key) => _box.read(key),
      removeLegacy: (key) => _box.remove(key),
      secrets: _secrets,
      writeSecure: (key, value) => _secure.write(key: key, value: value),
    );
  }

  @override
  dynamic getData({required String key}) {
    if (kSecretKeys.contains(key)) return _secrets[key];
    return _box.read(key);
  }

  @override
  Future<bool> saveData({required String key, required dynamic value}) async {
    if (!kSecretKeys.contains(key)) {
      await _box.write(key, value);
      return true;
    }

    // An empty value on a token key means delete, not writing "null".
    final text = value?.toString() ?? '';
    if (text.isEmpty) return removeData(key: key);

    // Mirror first: the running session keeps working even if the disk fails.
    _secrets[key] = text;
    try {
      await _secure.write(key: key, value: text);
      return true;
    } catch (e) {
      debugPrint('SecureTokenCache: could not save $key → $e');
      return false;
    }
  }

  @override
  Future<bool> removeData({required String key}) async {
    if (!kSecretKeys.contains(key)) {
      await _box.remove(key);
      return true;
    }

    _secrets.remove(key);
    try {
      await _secure.delete(key: key);
      return true;
    } catch (e) {
      debugPrint('SecureTokenCache: could not delete $key → $e');
      return false;
    }
  }

  @override
  Future<bool> containsKey({required String key}) async {
    if (kSecretKeys.contains(key)) return _secrets.containsKey(key);
    return _box.hasData(key);
  }

  @override
  Future<bool> clearData() async {
    await _box.erase();
    await wipeSecrets();
    return true;
  }

  /// Wipes secure storage and its mirror — e.g. after deleting the account.
  static Future<void> wipeSecrets() async {
    _secrets.clear();
    try {
      await _secure.deleteAll();
    } catch (e) {
      debugPrint('SecureTokenCache: could not wipe secure storage → $e');
    }
  }
}
