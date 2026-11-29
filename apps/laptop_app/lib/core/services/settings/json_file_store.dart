import 'dart:convert';
import 'dart:io';

/// A small JSON object in one file, written atomically (temp file + rename).
class JsonFileStore {
  JsonFileStore(this.file);

  final File file;

  /// Empty when the file is missing or unreadable: callers only keep hints here.
  Future<Map<String, Object?>> read() async {
    try {
      if (!await file.exists()) return {};
      final decoded = jsonDecode(await file.readAsString());
      return decoded is Map<String, Object?> ? decoded : {};
    } on Object {
      return {};
    }
  }

  Future<void> write(Map<String, Object?> values) async {
    await file.parent.create(recursive: true);
    final temp = File('${file.path}.tmp');
    await temp.writeAsString(jsonEncode(values), flush: true);
    await temp.rename(file.path);
  }
}
