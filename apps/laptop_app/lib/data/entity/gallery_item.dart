import 'package:memories_core/memories_core.dart';

/// One verified file of the library, as the gallery shows it.
class GalleryItem {
  const GalleryItem({
    required this.deviceId,
    required this.sha256,
    required this.relativePath,
    required this.absolutePath,
    required this.fileName,
    required this.type,
    required this.takenAt,
    required this.size,
    this.albums = const [],
    this.lastSeenAt,
  });

  final String deviceId;
  final String sha256;

  /// Posix-style, relative to the library root.
  final String relativePath;

  /// Resolved under the library root; never outside it.
  final String absolutePath;

  /// The name the phone gave the file.
  final String fileName;
  final MediaType type;

  /// UTC.
  final DateTime takenAt;
  final int size;
  final List<String> albums;

  /// UTC; null when unknown.
  final DateTime? lastSeenAt;

  bool get isVideo => type == MediaType.video;
}

/// A phone whose files are in the library (removed phones included: their files stay).
class GalleryDevice {
  const GalleryDevice({
    required this.deviceId,
    required this.deviceName,
    required this.platform,
    required this.items,
    this.isRemoved = false,
  });

  final String deviceId;
  final String deviceName;
  final String platform;
  final bool isRemoved;

  /// Newest seen first.
  final List<GalleryItem> items;
}

/// What the server's index holds for the gallery: the library root and each owner's verified
/// files, before their paths are resolved.
class LibrarySnapshot {
  const LibrarySnapshot({required this.libraryPath, required this.owners});

  final String libraryPath;
  final List<LibraryOwnerFiles> owners;
}

class LibraryOwnerFiles {
  const LibraryOwnerFiles({
    required this.deviceId,
    required this.deviceName,
    required this.platform,
    required this.isRemoved,
    required this.files,
  });

  final String deviceId;
  final String deviceName;
  final String platform;
  final bool isRemoved;
  final List<LibraryFileRef> files;
}

/// A server-side `LibraryFile` reduced to what the gallery needs.
class LibraryFileRef {
  const LibraryFileRef({
    required this.relativePath,
    required this.item,
    this.lastSeenAt,
  });

  final String relativePath;
  final MediaItem item;
  final DateTime? lastSeenAt;
}
