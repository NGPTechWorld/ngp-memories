/// Which albums a backup takes.
enum AlbumFilterMode {
  /// Every photo and video.
  all,

  /// Only photos and videos inside at least one chosen album.
  only,

  /// Everything except photos and videos inside a chosen album.
  except;

  static AlbumFilterMode fromName(Object? name) =>
      AlbumFilterMode.values.firstWhere(
        (mode) => mode.name == name,
        orElse: () => AlbumFilterMode.all,
      );
}

/// The user's album choice. Album names match `MediaItem.albums` / `GalleryService.albums()`.
class AlbumFilter {
  const AlbumFilter({required this.mode, this.albums = const {}});

  static const all = AlbumFilter(mode: AlbumFilterMode.all);

  final AlbumFilterMode mode;
  final Set<String> albums;

  /// Whether this filter leaves anything out. `except` with nothing chosen takes everything.
  bool get isActive => switch (mode) {
    AlbumFilterMode.all => false,
    AlbumFilterMode.only => true,
    AlbumFilterMode.except => albums.isNotEmpty,
  };

  /// Whether an asset sitting in [assetAlbums] is backed up. An excluded album wins over any other
  /// album the asset is also in; an asset in no album is only left out by `only`.
  bool includes(List<String> assetAlbums) => switch (mode) {
    AlbumFilterMode.all => true,
    AlbumFilterMode.only => assetAlbums.any(albums.contains),
    AlbumFilterMode.except => !assetAlbums.any(albums.contains),
  };

  @override
  bool operator ==(Object other) =>
      other is AlbumFilter &&
      other.mode == mode &&
      other.albums.length == albums.length &&
      other.albums.containsAll(albums);

  @override
  int get hashCode => Object.hash(mode, Object.hashAllUnordered(albums));
}
