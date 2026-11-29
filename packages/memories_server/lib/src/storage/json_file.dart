import 'dart:convert';
import 'dart:io';

Future<Object?> readJson(File file) async {
  if (!await file.exists()) return null;
  return jsonDecode(await file.readAsString());
}

/// Writes to a temp file then renames, so a crash never leaves half a JSON file.
Future<void> writeJsonAtomic(File file, Object? value) async {
  await file.parent.create(recursive: true);
  final temp = File('${file.path}.tmp');
  await temp.writeAsString(jsonEncode(value), flush: true);
  await temp.rename(file.path);
}
