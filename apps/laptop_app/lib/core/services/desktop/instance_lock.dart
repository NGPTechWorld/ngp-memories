import 'dart:io';

import 'package:path/path.dart' as p;

/// One app instance per user: two servers writing the same library index would lose updates.
class InstanceLock {
  InstanceLock._(this._file);

  final RandomAccessFile _file;

  /// Null when another instance holds the lock.
  static Future<InstanceLock?> acquire(Directory configDir) async {
    await configDir.create(recursive: true);
    final file = await File(
      p.join(configDir.path, 'instance.lock'),
    ).open(mode: FileMode.append);
    try {
      await file.lock(FileLock.exclusive);
      return InstanceLock._(file);
    } on FileSystemException {
      await file.close();
      return null;
    }
  }

  Future<void> release() async {
    await _file.unlock();
    await _file.close();
  }
}
