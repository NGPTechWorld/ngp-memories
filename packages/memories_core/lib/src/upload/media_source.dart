import 'dart:io';

import '../model/media_item.dart';

/// Where the engine reads bytes from: the phone gallery in the app, files or memory in tests.
abstract interface class MediaSource {
  Future<List<int>> readChunk(MediaItem item, int offset, int length);
}

class FileMediaSource implements MediaSource {
  FileMediaSource(this._filesByLocalId);

  final Map<String, File> _filesByLocalId;

  @override
  Future<List<int>> readChunk(MediaItem item, int offset, int length) async {
    final source = _filesByLocalId[item.localId];
    if (source == null) {
      throw FileSystemException('Unknown media item', item.localId);
    }
    final file = await source.open();
    try {
      await file.setPosition(offset);
      return await file.read(length);
    } finally {
      await file.close();
    }
  }
}
