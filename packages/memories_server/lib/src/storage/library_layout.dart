import 'dart:io';

import 'package:memories_core/memories_core.dart';
import 'package:path/path.dart' as p;

class LibraryLayout {
  LibraryLayout(this.root);

  final Directory root;

  Directory get ngpDir => Directory(p.join(root.path, '.ngp'));
  Directory get indexDir => Directory(p.join(ngpDir.path, 'index'));
  File partialFile(String sha256) =>
      File(p.join(ngpDir.path, 'partial', '$sha256.part'));
  File get albumsFile => File(p.join(ngpDir.path, 'albums.json'));

  /// Picks a free path `<device>/<yyyy>/<mm>/<name>` (adding " (2)", " (3)" on
  /// collision) and creates its folder. The caller moves the verified file there.
  Future<File> reserveDestination({
    required String deviceName,
    required MediaItem item,
    DateTime Function(DateTime utc)? toLocal,
  }) async {
    final local = (toLocal ?? (DateTime value) => value.toLocal())(
      item.takenAt,
    );
    final folder = Directory(
      p.join(
        root.path,
        _safe(deviceName),
        local.year.toString().padLeft(4, '0'),
        local.month.toString().padLeft(2, '0'),
      ),
    );
    await folder.create(recursive: true);
    final name = _safe(item.originalFilename);
    final stem = p.basenameWithoutExtension(name);
    final extension = p.extension(name);
    var candidate = File(p.join(folder.path, name));
    for (var n = 2; await candidate.exists(); n++) {
      candidate = File(p.join(folder.path, '$stem ($n)$extension'));
    }
    return candidate;
  }

  /// Posix-style path relative to [root], whatever the host OS.
  String relativePath(File file) =>
      p.posix.joinAll(p.split(p.relative(file.path, from: root.path)));

  /// Device names Windows reserves, with or without an extension (`nul.txt` is still `NUL`).
  static final _reserved = RegExp(
    r'^(con|prn|aux|nul|com[1-9]|lpt[1-9])(\..*)?$',
    caseSensitive: false,
  );

  static String _safe(String name) {
    final cleaned = name
        .replaceAll(RegExp(r'[\\/:*?"<>|\x00-\x1F]'), '_')
        .replaceAll('..', '_')
        .replaceAll(RegExp(r'[. ]+$'), '');
    if (cleaned.isEmpty) return '_';
    // A leading dot hides the entry, and would let a device called `.ngp` reach the internal folder.
    if (cleaned.startsWith('.') || _reserved.hasMatch(cleaned)) {
      return '_$cleaned';
    }
    return cleaned;
  }
}
