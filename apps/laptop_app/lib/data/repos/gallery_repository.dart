import 'package:get/get.dart';
import 'package:path/path.dart' as p;

import 'package:laptop_app/core/services/desktop/file_actions_service.dart';
import 'package:laptop_app/data/entity/gallery_item.dart';
import 'package:laptop_app/data/models/app_failure.dart';
import 'package:laptop_app/data/models/app_response.dart';
import 'package:laptop_app/data/repos/server_repository.dart';

/// The library on disk as an in-app gallery: verified files only, read through the server's
/// index, and the OS actions on one file.
abstract class GalleryRepository {
  /// Phones that have verified files, each with its files newest seen first.
  Future<AppResponse<List<GalleryDevice>>> load();

  Future<AppResponse<bool>> openInDefaultApp(GalleryItem item);

  Future<AppResponse<bool>> showInFolder(GalleryItem item);
}

class ImpGalleryRepository extends GetxService implements GalleryRepository {
  ImpGalleryRepository({required this._server, required this._files});

  final ServerRepository _server;
  final FileActionsService _files;

  /// [relativePath] (posix, from the index) resolved under [root], or null when it is empty,
  /// absolute, points into the internal `.ngp` folder or leaves [root] (`..`).
  static String? resolveUnder(String root, String relativePath) {
    if (relativePath.trim().isEmpty) return null;
    if (p.posix.isAbsolute(relativePath) ||
        p.windows.isAbsolute(relativePath) ||
        p.isAbsolute(relativePath)) {
      return null;
    }
    final base = p.normalize(p.absolute(root));
    // Both separators on every OS: on macOS a backslash is not a separator, so `..\x.jpg` would
    // otherwise stay one name and dodge the `..` check.
    final parts = relativePath.split(RegExp(r'[\\/]'));
    final resolved = p.normalize(p.joinAll([base, ...parts]));
    if (!p.isWithin(base, resolved)) return null;
    final first = p.split(p.relative(resolved, from: base)).first;
    if (first == '.ngp') return null;
    return resolved;
  }

  @override
  Future<AppResponse<List<GalleryDevice>>> load() async {
    final snapshot = _server.librarySnapshot();
    if (!snapshot.success) return AppResponse.fail(snapshot.failure!);
    try {
      final root = snapshot.data!.libraryPath;
      return AppResponse.ok([
        for (final owner in snapshot.data!.owners)
          if (_items(root, owner) case final items when items.isNotEmpty)
            GalleryDevice(
              deviceId: owner.deviceId,
              deviceName: owner.deviceName,
              platform: owner.platform,
              isRemoved: owner.isRemoved,
              items: items,
            ),
      ]);
    } on Object {
      return AppResponse.fail(const AppFailure(FailureCode.unknown));
    }
  }

  static List<GalleryItem> _items(String root, LibraryOwnerFiles owner) => [
    for (final file in owner.files)
      if (resolveUnder(root, file.relativePath) case final path?)
        GalleryItem(
          deviceId: owner.deviceId,
          sha256: file.item.sha256,
          relativePath: file.relativePath,
          absolutePath: path,
          fileName: file.item.originalFilename,
          type: file.item.type,
          takenAt: file.item.takenAt,
          size: file.item.size,
          albums: file.item.albums,
          lastSeenAt: file.lastSeenAt,
        ),
  ];

  @override
  Future<AppResponse<bool>> openInDefaultApp(GalleryItem item) =>
      _run(() => _files.openFile(item.absolutePath));

  @override
  Future<AppResponse<bool>> showInFolder(GalleryItem item) =>
      _run(() => _files.showInFolder(item.absolutePath));

  Future<AppResponse<bool>> _run(Future<bool> Function() action) async {
    try {
      if (await action()) return AppResponse.ok(true);
    } on Object {
      // Reported below.
    }
    return AppResponse.fail(const AppFailure(FailureCode.openFileFailed));
  }
}
