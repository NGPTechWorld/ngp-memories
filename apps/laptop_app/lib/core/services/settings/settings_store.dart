import 'dart:convert';
import 'dart:io';

import 'package:path/path.dart' as p;

/// `settings.json` in the app support folder, written atomically (temp file + rename).
class SettingsStore {
  SettingsStore(this.configDir);

  final Directory configDir;

  File get file => File(p.join(configDir.path, 'settings.json'));

  /// The TLS certificate and key live here (passed to `MemoriesServer.start` as `configDir`).
  Directory get certificateDir => Directory(p.join(configDir.path, 'tls'));

  /// Null when there is no file yet (first run). Throws [FormatException] when it is unreadable.
  Future<Map<String, Object?>?> read() async {
    if (!await file.exists()) return null;
    final decoded = jsonDecode(await file.readAsString());
    if (decoded is! Map<String, Object?>) {
      throw const FormatException('settings.json is not an object');
    }
    return decoded;
  }

  Future<void> write(Map<String, Object?> values) async {
    await configDir.create(recursive: true);
    final temp = File('${file.path}.tmp');
    await temp.writeAsString(
      const JsonEncoder.withIndent('  ').convert(values),
      flush: true,
    );
    await temp.rename(file.path);
  }
}
