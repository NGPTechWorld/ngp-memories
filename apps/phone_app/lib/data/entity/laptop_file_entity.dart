import 'package:memories_core/memories_core.dart';

import '/core/services/gallery/gallery_service.dart';

/// Where one of this phone's files stands, as the "what's on the laptop" screen shows it.
enum LaptopFileStatus {
  /// On the phone, and the laptop holds this exact version, verified.
  verified,

  /// On the phone, not on the laptop yet (new, edited, or never scanned).
  pending,

  /// On the phone, left out of backups by the album choice, and not on the laptop.
  excluded,

  /// On the laptop, verified; deleted from the phone.
  laptopOnly,

  /// On the laptop, verified; the app cannot tell whether it is still on the phone because photo
  /// access is limited or denied. Never shown as deleted.
  savedNotVisible,
}

class LaptopFileEntity {
  const LaptopFileEntity({
    required this.localId,
    required this.filename,
    required this.type,
    required this.takenAt,
    required this.size,
    required this.status,
  });

  final String localId;
  final String filename;
  final MediaType type;

  /// UTC.
  final DateTime takenAt;
  final int size;
  final LaptopFileStatus status;

  /// Still in this phone's gallery: only these get a local thumbnail.
  bool get onPhone =>
      status == LaptopFileStatus.verified ||
      status == LaptopFileStatus.pending ||
      status == LaptopFileStatus.excluded;
}

class LaptopFilesEntity {
  const LaptopFilesEntity({required this.files, required this.access});

  final List<LaptopFileEntity> files;
  final GalleryAccess access;
}
