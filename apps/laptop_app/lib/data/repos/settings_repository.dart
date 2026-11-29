import 'package:get/get.dart';

import 'package:laptop_app/core/services/desktop/folder_service.dart';
import 'package:laptop_app/core/services/settings/app_paths.dart';
import 'package:laptop_app/core/services/settings/settings_store.dart';
import 'package:laptop_app/data/entity/laptop_settings.dart';
import 'package:laptop_app/data/models/app_failure.dart';
import 'package:laptop_app/data/models/app_response.dart';

abstract class SettingsRepository {
  /// `data` is null on first run (no settings yet) and when the file is unreadable: the user
  /// then picks again, and choosing the same library folder keeps everything (the index lives
  /// in the library, not in the settings).
  Future<AppResponse<LaptopSettings?>> load();

  Future<AppResponse<LaptopSettings>> save(LaptopSettings settings);

  /// Library `~/Pictures/NGP Memories`, the computer name, port 47321, Arabic.
  LaptopSettings defaults();

  /// `data` is null when the user cancelled.
  Future<AppResponse<String?>> pickFolder({String? initialPath});

  Future<AppResponse<bool>> openFolder(String path);
}

class ImpSettingsRepository extends GetxService implements SettingsRepository {
  ImpSettingsRepository({
    required this._store,
    required this._paths,
    required this._folders,
    String Function()? laptopName,
  }) : _laptopName = laptopName ?? AppPaths.defaultLaptopName;

  final SettingsStore _store;
  final AppPaths _paths;
  final FolderService _folders;
  final String Function() _laptopName;

  @override
  Future<AppResponse<LaptopSettings?>> load() async {
    try {
      final map = await _store.read();
      return AppResponse.ok(map == null ? null : LaptopSettings.fromMap(map));
    } on FormatException {
      return AppResponse.ok(null);
    } on TypeError {
      // A field is missing or has the wrong type.
      return AppResponse.ok(null);
    } on Object {
      return AppResponse.fail(
        const AppFailure(FailureCode.settingsUnavailable),
      );
    }
  }

  @override
  Future<AppResponse<LaptopSettings>> save(LaptopSettings settings) async {
    try {
      await _store.write(settings.toMap());
      return AppResponse.ok(settings);
    } on Object {
      return AppResponse.fail(
        const AppFailure(FailureCode.settingsUnavailable),
      );
    }
  }

  @override
  LaptopSettings defaults() => LaptopSettings(
    libraryPath: _paths.defaultLibraryPath,
    laptopName: _laptopName(),
    port: LaptopSettings.defaultPort,
    languageCode: LaptopSettings.defaultLanguageCode,
  );

  @override
  Future<AppResponse<String?>> pickFolder({String? initialPath}) async {
    try {
      return AppResponse.ok(
        await _folders.pickFolder(initialPath: initialPath),
      );
    } on Object {
      return AppResponse.fail(const AppFailure(FailureCode.openFolderFailed));
    }
  }

  @override
  Future<AppResponse<bool>> openFolder(String path) async {
    try {
      if (await _folders.openFolder(path)) return AppResponse.ok(true);
    } on Object {
      // Reported below.
    }
    return AppResponse.fail(const AppFailure(FailureCode.openFolderFailed));
  }
}
