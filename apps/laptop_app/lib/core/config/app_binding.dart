import 'dart:io';

import 'package:flutter/services.dart';
import 'package:get/get.dart';
import 'package:path/path.dart' as p;

import 'package:laptop_app/core/routes/app_navigator.dart';
import 'package:laptop_app/core/services/desktop/file_actions_service.dart';
import 'package:laptop_app/core/services/desktop/folder_service.dart';
import 'package:laptop_app/core/services/desktop/instance_lock.dart';
import 'package:laptop_app/core/services/desktop/startup_service.dart';
import 'package:laptop_app/core/services/desktop/tray_service.dart';
import 'package:laptop_app/core/services/server/service_advertiser.dart';
import 'package:laptop_app/core/services/settings/app_paths.dart';
import 'package:laptop_app/core/services/settings/json_file_store.dart';
import 'package:laptop_app/core/services/settings/language_service.dart';
import 'package:laptop_app/core/services/settings/settings_store.dart';
import 'package:laptop_app/core/translations/app_translation.dart';
import 'package:laptop_app/core/utils/clock.dart';
import 'package:laptop_app/data/repos/gallery_repository.dart';
import 'package:laptop_app/data/repos/legal_repository.dart';
import 'package:laptop_app/data/repos/server_repository.dart';
import 'package:laptop_app/data/repos/settings_repository.dart';

/// Global dependencies and one-time init. Everything is programmed to its contract
/// (`Get.find<ServerRepository>()`), so tests swap in fakes.
class AppBinding extends Bindings {
  AppBinding({
    required this.paths,
    required this.lock,
    required this.initialLanguage,
  });

  final AppPaths paths;
  final InstanceLock lock;
  final String initialLanguage;

  @override
  void dependencies() {
    final store = SettingsStore(paths.configDir);
    Get.put<Clock>(const Clock(), permanent: true);
    Get.put<AppNavigator>(const AppNavigator(), permanent: true);
    Get.put<LanguageService>(
      LanguageService(initialCode: initialLanguage),
      permanent: true,
    );
    Get.put<SettingsRepository>(
      ImpSettingsRepository(
        store: store,
        paths: paths,
        folders: ImpFolderService(),
      ),
      permanent: true,
    );
    final server = Get.put<ServerRepository>(
      ImpServerRepository(
        certificateDir: store.certificateDir,
        advertiser: BonsoirAdvertiser(),
        state: JsonFileStore(
          File(p.join(paths.configDir.path, 'server_state.json')),
        ),
      ),
      permanent: true,
    );
    Get.put<GalleryRepository>(
      ImpGalleryRepository(server: server, files: ImpFileActionsService()),
      permanent: true,
    );
    Get.put<LegalRepository>(
      ImpLegalRepository(bundle: rootBundle),
      permanent: true,
    );
    Get.put<StartupService>(
      StartupService(
        registry: WindowsStartupRegistry(),
        marker: File(p.join(paths.configDir.path, 'startup_default_applied')),
        executable: Platform.resolvedExecutable,
      ),
      permanent: true,
    );
    Get.put<TrayService>(
      TrayService(
        onQuit: () async {
          await server.stop();
          await lock.release();
        },
      ),
      permanent: true,
    );
  }

  /// After `dependencies()`, before `runApp`.
  static Future<void> init(AppTranslations translations) async {
    // The tray menu is built before GetMaterialApp exists: register the texts and the locale
    // now, or `.tr` would return the raw keys.
    Get.addTranslations(translations.keys);
    Get.locale = Get.find<LanguageService>().locale;
    final tray = Get.find<TrayService>();
    await tray.init();
    await Get.find<StartupService>().init();
    ever(Get.find<LanguageService>().languageCode, (_) => tray.refreshMenu());
  }
}
