import 'dart:typed_data';

import 'package:memories_core/memories_core.dart';

import '/core/services/gallery/gallery_service.dart';
import '/data/entity/laptop_file_entity.dart';
import '/data/enums/run_kind.dart';
import '/data/models/app_failure.dart';
import '/data/models/app_response.dart';
import '/data/repos/laptop_repository.dart';
import '/data/repos/library_repository.dart';
import '/data/repos/pairing_repository.dart';
import '/data/repos/restore_repository.dart';
import '/data/repos/status_repository.dart';

/// This phone's files as the laptop holds them, next to what the phone has now.
abstract class LaptopFilesRepository {
  /// `GET /library` filtered to this phone, joined with the gallery and its cached hashes.
  /// Read-only: it sends no inventory and hashes nothing.
  Future<AppResponse<LaptopFilesEntity>> load();

  /// A local gallery preview for [localId]; null data when the asset is not on the phone.
  /// Thumbnails are never downloaded from the laptop.
  Future<AppResponse<Uint8List?>> thumbnail(String localId);
}

class ImpLaptopFilesRepository implements LaptopFilesRepository {
  ImpLaptopFilesRepository({
    required this._laptop,
    required this._library,
    required this._gallery,
    required this._status,
    required this._pairing,
  });

  final LaptopRepository _laptop;
  final LibraryRepository _library;
  final GalleryService _gallery;
  final StatusRepository _status;
  final PairingRepository _pairing;

  @override
  Future<AppResponse<LaptopFilesEntity>> load() async {
    final deviceId = _pairing.current?.deviceId;
    if (deviceId == null) {
      return const AppResponse.fail(AppFailure(FailureKind.notPaired));
    }
    // The hash cache is only opened under the run lock; a running backup owns it.
    final lock = await _status.acquireLock(kind: RunKind.listing);
    if (lock == null) {
      return const AppResponse.fail(AppFailure(FailureKind.alreadyRunning));
    }
    final AppResponse<PhoneListing> peeked;
    try {
      peeked = await _library.peek();
    } finally {
      await lock.release();
    }
    if (!peeked.success) return AppResponse.fail(peeked.failure!);
    final listing = peeked.data!;

    final connected = await _laptop.connect();
    if (!connected.success) return AppResponse.fail(connected.failure!);
    final client = connected.data!.client;
    try {
      final library = await client.library();
      return AppResponse.ok(
        LaptopFilesEntity(
          files: _join(listing, latestPerLocalId(library.items, deviceId)),
          access: listing.access,
        ),
      );
    } on MemoriesException catch (error) {
      return AppResponse.fail(failureFor(error));
    } on Object catch (error) {
      return AppResponse.fail(AppFailure(FailureKind.unexpected, '$error'));
    } finally {
      client.close();
    }
  }

  /// [onLaptop] holds verified items only (`GET /library` lists verified blobs).
  static List<LaptopFileEntity> _join(
    PhoneListing listing,
    List<MediaItem> onLaptop,
  ) {
    final verifiedSha = {for (final item in onLaptop) item.sha256};
    final onPhone = <String>{};
    final files = <LaptopFileEntity>[];
    for (final peeked in listing.assets) {
      final asset = peeked.asset;
      onPhone.add(asset.id);
      final sha = peeked.sha256;
      files.add(
        LaptopFileEntity(
          localId: asset.id,
          filename: asset.filename,
          type: asset.kind == GalleryMediaKind.video
              ? MediaType.video
              : MediaType.photo,
          takenAt: asset.takenAt,
          size: asset.size,
          // A copy already verified on the laptop stays verified whatever the album choice.
          status: sha != null && verifiedSha.contains(sha)
              ? LaptopFileStatus.verified
              : peeked.excluded
              ? LaptopFileStatus.excluded
              : LaptopFileStatus.pending,
        ),
      );
    }
    final seesEverything = listing.access == GalleryAccess.full;
    for (final item in onLaptop) {
      if (onPhone.contains(item.localId)) continue;
      files.add(
        LaptopFileEntity(
          localId: item.localId,
          filename: item.originalFilename,
          type: item.type,
          takenAt: item.takenAt,
          size: item.size,
          status: seesEverything
              ? LaptopFileStatus.laptopOnly
              : LaptopFileStatus.savedNotVisible,
        ),
      );
    }
    return files;
  }

  @override
  Future<AppResponse<Uint8List?>> thumbnail(String localId) async {
    try {
      return AppResponse.ok(await _gallery.thumbnail(localId));
    } on Object catch (error) {
      return AppResponse.fail(AppFailure(FailureKind.unexpected, '$error'));
    }
  }
}
