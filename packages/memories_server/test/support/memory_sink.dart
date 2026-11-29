import 'dart:io';

import 'package:memories_core/memories_core.dart';

/// Keeps restored files in memory; can fail or report a full disk for chosen hashes.
class MemorySink implements RestoreSink {
  final Map<String, List<int>> saved = {};
  final Map<String, List<String>> albumsBySha = {};
  final Set<String> alreadyHere = {};
  final Set<String> failOn = {};
  final Set<String> diskFullOn = {};

  @override
  Future<bool> has(String sha256) async => alreadyHere.contains(sha256);

  @override
  Future<void> save(File verifiedFile, MediaItem item) async {
    if (diskFullOn.contains(item.sha256)) {
      throw FileSystemException(
        'simulated full phone',
        verifiedFile.path,
        const OSError('No space left on device', 28),
      );
    }
    if (failOn.contains(item.sha256)) {
      throw const FileSystemException('simulated gallery failure');
    }
    saved[item.sha256] = await verifiedFile.readAsBytes();
    albumsBySha[item.sha256] = item.albums;
  }
}
