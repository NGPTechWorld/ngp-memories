import 'media_type.dart';

/// One photo or video as it exists on one phone.
class MediaItem {
  MediaItem({
    required this.localId,
    required this.sha256,
    required this.size,
    required this.type,
    required DateTime takenAt,
    required this.originalFilename,
    List<String> albums = const [],
  }) : takenAt = takenAt.toUtc(),
       albums = List.unmodifiable(albums);

  factory MediaItem.fromMap(Map<String, Object?> map) => MediaItem(
    localId: map['local_id']! as String,
    sha256: map['sha256']! as String,
    size: map['size']! as int,
    type: MediaType.fromName(map['type']! as String),
    takenAt: DateTime.parse(map['taken_at']! as String),
    originalFilename: map['original_filename']! as String,
    albums: (map['albums'] as List<Object?>? ?? const []).cast<String>(),
  );

  final String localId;
  final String sha256;
  final int size;
  final MediaType type;
  final DateTime takenAt;
  final String originalFilename;
  final List<String> albums;

  Map<String, Object?> toMap() => {
    'local_id': localId,
    'sha256': sha256,
    'size': size,
    'type': type.name,
    'taken_at': takenAt.toIso8601String(),
    'original_filename': originalFilename,
    'albums': albums,
  };

  @override
  bool operator ==(Object other) =>
      other is MediaItem &&
      other.localId == localId &&
      other.sha256 == sha256 &&
      other.size == size &&
      other.type == type &&
      other.takenAt == takenAt &&
      other.originalFilename == originalFilename &&
      _sameList(other.albums, albums);

  @override
  int get hashCode => Object.hash(
    localId,
    sha256,
    size,
    type,
    takenAt,
    originalFilename,
    Object.hashAll(albums),
  );

  static bool _sameList(List<String> a, List<String> b) {
    if (a.length != b.length) return false;
    for (var i = 0; i < a.length; i++) {
      if (a[i] != b[i]) return false;
    }
    return true;
  }
}
