import 'dart:io';
import 'dart:typed_data';

/// What the user let the app see. Only [full] can ever lead to "all safe".
enum GalleryAccess { full, limited, denied }

enum GalleryMediaKind { photo, video }

/// One photo or video as the gallery reports it, before hashing.
class GalleryAsset {
  const GalleryAsset({
    required this.id,
    required this.kind,
    required this.takenAt,
    required this.modifiedAtSeconds,
    required this.size,
    required this.filename,
  });

  final String id;
  final GalleryMediaKind kind;

  /// UTC.
  final DateTime takenAt;
  final int modifiedAtSeconds;

  /// Bytes of the original file as the gallery reports it (0 when unknown).
  final int size;
  final String filename;
}

/// The gallery's [title], or a name made from [takenAt] and the type when it has none (some
/// galleries, older Huawei phones among them, report no display name). The laptop refuses an
/// inventory with an empty name, so one unnamed file would otherwise fail the whole backup.
String galleryFilename({
  required String? title,
  required GalleryMediaKind kind,
  required DateTime takenAt,
  String? mimeType,
}) {
  if (title != null && title.trim().isNotEmpty) return title;
  String two(int value) => value.toString().padLeft(2, '0');
  final t = takenAt.toUtc();
  final stamp =
      '${t.year.toString().padLeft(4, '0')}${two(t.month)}${two(t.day)}_'
      '${two(t.hour)}${two(t.minute)}${two(t.second)}';
  final isVideo = kind == GalleryMediaKind.video;
  final extension =
      _extensions[mimeType?.toLowerCase()] ?? (isVideo ? 'mp4' : 'jpg');
  return '${isVideo ? 'VID' : 'IMG'}_$stamp.$extension';
}

const _extensions = {
  'image/jpeg': 'jpg',
  'image/jpg': 'jpg',
  'image/png': 'png',
  'image/gif': 'gif',
  'image/webp': 'webp',
  'image/heic': 'heic',
  'image/heif': 'heif',
  'image/bmp': 'bmp',
  'image/x-ms-bmp': 'bmp',
  'image/x-adobe-dng': 'dng',
  'video/mp4': 'mp4',
  'video/3gpp': '3gp',
  'video/quicktime': 'mov',
  'video/x-matroska': 'mkv',
  'video/webm': 'webm',
};

/// A user album and how many photos and videos it holds.
class GalleryAlbum {
  const GalleryAlbum({required this.name, required this.count});

  final String name;
  final int count;
}

/// The phone's photo library. `PhotoManagerGalleryService` in the app, a fake in tests.
abstract class GalleryService {
  Future<GalleryAccess> access();

  /// Asks the user when the app has not asked yet; returns the resulting access.
  Future<GalleryAccess> requestAccess();

  Future<void> openSettings();

  /// Every photo and video the app can see.
  Future<List<GalleryAsset>> assets();

  /// The user's albums (the names [albumsByAssetId] uses), biggest first.
  Future<List<GalleryAlbum>> albums();

  /// Album names per asset id (an asset can sit in several albums).
  Future<Map<String, List<String>>> albumsByAssetId();

  /// How many photos and videos were created or modified at or after [since] (an upper bound:
  /// an asset can be counted twice). Cheap: no file is opened.
  Future<int> countChangedSince(DateTime since);

  /// A small square preview of a local asset, or null when it is gone. Nothing is downloaded.
  Future<Uint8List?> thumbnail(String assetId, {int size = 200});

  /// The original, unmodified file, or null when the asset is gone or unreadable.
  Future<File?> originalFile(String assetId);

  /// Saves [file] to the gallery inside [albums] and returns the new asset.
  Future<GalleryAsset> save(
    File file, {
    required GalleryMediaKind kind,
    required String filename,
    required DateTime takenAt,
    required List<String> albums,
  });
}
