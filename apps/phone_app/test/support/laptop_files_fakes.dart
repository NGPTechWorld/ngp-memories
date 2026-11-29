import 'dart:typed_data';

import 'package:memories_core/memories_core.dart';
import 'package:phone_app/core/services/gallery/gallery_service.dart';
import 'package:phone_app/data/entity/laptop_file_entity.dart';
import 'package:phone_app/data/models/app_response.dart';
import 'package:phone_app/data/repos/laptop_files_repository.dart';

LaptopFileEntity laptopFile(
  String id, {
  LaptopFileStatus status = LaptopFileStatus.verified,
  MediaType type = MediaType.photo,
  DateTime? takenAt,
  int size = 2048,
  String? filename,
}) => LaptopFileEntity(
  localId: id,
  filename: filename ?? '$id.${type == MediaType.video ? 'mp4' : 'jpg'}',
  type: type,
  takenAt: takenAt ?? DateTime.utc(2026, 11, 20, 18),
  size: size,
  status: status,
);

class FakeLaptopFilesRepository implements LaptopFilesRepository {
  AppResponse<LaptopFilesEntity> next = const AppResponse.ok(
    LaptopFilesEntity(files: [], access: GalleryAccess.full),
  );
  int loads = 0;
  final List<String> thumbnailsAsked = [];

  @override
  Future<AppResponse<LaptopFilesEntity>> load() async {
    loads++;
    return next;
  }

  @override
  Future<AppResponse<Uint8List?>> thumbnail(String localId) async {
    thumbnailsAsked.add(localId);
    return const AppResponse.ok(null);
  }
}
