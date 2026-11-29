import 'dart:async';
import 'dart:io';

import 'package:device_info_plus/device_info_plus.dart';
import 'package:get/get.dart';
import 'package:hive_ce/hive_ce.dart';
import 'package:path/path.dart' as p;
import 'package:path_provider/path_provider.dart';
import 'package:photo_manager/photo_manager.dart';
import 'package:workmanager/workmanager.dart';

import '/core/config/background_entry.dart';
import '/core/services/background/background_scheduler.dart';
import '/core/services/cache/cache_keys.dart';
import '/core/services/cache/cache_service.dart';
import '/core/services/cache/secure_token_cache.dart';
import '/core/services/device/device_profile_service.dart';
import '/core/services/discovery/laptop_discovery.dart';
import '/core/services/gallery/gallery_service.dart';
import '/core/services/gallery/photo_manager_gallery_service.dart';
import '/core/services/hash_cache/hash_cache_service.dart';
import '/core/services/notifications/notification_service.dart';
import '/core/services/notifications/run_notifier.dart';
import '/core/services/settings/app_settings_service.dart';
import '/core/translations/app_translation.dart';
import '/data/repos/app_info_repository.dart';
import '/data/repos/backup_repository.dart';
import '/data/repos/laptop_files_repository.dart';
import '/data/repos/laptop_repository.dart';
import '/data/repos/library_repository.dart';
import '/data/repos/pairing_repository.dart';
import '/data/repos/reminder_repository.dart';
import '/data/repos/restore_repository.dart';
import '/data/repos/status_repository.dart';

/// Central dependency injection and one-time initialisation, for the UI and for background runs.
class AppBinding extends Bindings {
  @override
  void dependencies() {
    final cache = Get.put<CacheService>(SecureTokenCache(), permanent: true);
    final settings = Get.put(AppSettingsService(cache), permanent: true);
    final notifications = Get.put(NotificationService(), permanent: true);
    Get.put<GalleryService>(PhotoManagerGalleryService(), permanent: true);
    Get.lazyPut<DeviceProfileService>(
      () => ImpDeviceProfileService(),
      fenix: true,
    );
    Get.put<HashCacheService>(HiveHashCacheService(), permanent: true);
    Get.put<LaptopDiscovery>(BonsoirLaptopDiscovery(), permanent: true);
    Get.put<BackgroundScheduler>(
      WorkmanagerBackgroundScheduler(
        scheduleReminder: (slot, texts) => notifications.scheduleWeeklyReminder(
          firstSlot: slot,
          channelName: texts.channelName,
          title: texts.reminderTitle,
          body: texts.reminderBody,
        ),
        cancelReminder: notifications.cancelReminder,
        readAppliedSignature: () =>
            cache.getData(key: kAppliedScheduleSignature) as String?,
        writeAppliedSignature: (signature) =>
            cache.saveData(key: kAppliedScheduleSignature, value: signature),
      ),
      permanent: true,
    );

    Get.put<StatusRepository>(
      ImpStatusRepository(
        () async => Directory(
          p.join((await getApplicationSupportDirectory()).path, 'status'),
        ),
      ),
      permanent: true,
    );
    final pairing = Get.put<PairingRepository>(
      ImpPairingRepository(
        cache: cache,
        deviceName: _deviceName,
        platform: Platform.isIOS ? 'ios' : 'android',
        status: Get.find<StatusRepository>(),
      ),
      permanent: true,
    );
    final laptop = Get.put<LaptopRepository>(
      ImpLaptopRepository(pairing: pairing, discovery: Get.find()),
      permanent: true,
    );
    final library = Get.put<LibraryRepository>(
      ImpLibraryRepository(
        gallery: Get.find(),
        hashCache: Get.find(),
        albumFilter: () => settings.albumFilter.value,
      ),
      permanent: true,
    );
    final runNotifier = Get.put<RunNotifier>(
      ImpRunNotifier(
        notifications,
        languageCode: () => settings.languageCode.value,
      ),
      permanent: true,
    );
    Get.put<BackupRepository>(
      ImpBackupRepository(
        library: library,
        laptop: laptop,
        status: Get.find(),
        notifier: runNotifier,
      ),
      permanent: true,
    );
    Get.put<RestoreRepository>(
      ImpRestoreRepository(
        laptop: laptop,
        library: library,
        gallery: Get.find(),
        status: Get.find(),
        tempDir: () async =>
            Directory(p.join((await getTemporaryDirectory()).path, 'restore')),
        notifier: runNotifier,
      ),
      permanent: true,
    );
    Get.put<ReminderRepository>(
      ImpReminderRepository(
        notifications: notifications,
        settings: Get.find(),
        status: Get.find(),
        cache: cache,
      ),
      permanent: true,
    );
    Get.lazyPut<AppInfoRepository>(
      () => ImpAppInfoRepository(cache: cache),
      fenix: true,
    );
    Get.lazyPut<LaptopFilesRepository>(
      () => ImpLaptopFilesRepository(
        laptop: laptop,
        library: library,
        gallery: Get.find(),
        status: Get.find(),
        pairing: pairing,
      ),
      fenix: true,
    );
  }

  /// Async init for the UI isolate, called from `main()` before `runApp`.
  static Future<void> init() async {
    // Lets the run lock tell that a home-screen backup it finds was left by a previous UI.
    final status = Get.find<StatusRepository>();
    if (status is ImpStatusRepository) status.isUiIsolate = true;
    await _initShared();
    await Workmanager().initialize(callbackDispatcher);
    // Counts two weeks from the last completed backup (or from now, on the first launch).
    unawaited(Get.find<ReminderRepository>().refresh());
  }

  /// Init for a background task. Safe to call when the UI isolate already set everything up
  /// (WorkManager can run a one-off task on the live engine).
  static Future<void> initBackground() async {
    if (Get.isRegistered<BackupRepository>()) return;
    AppBinding().dependencies();
    await _initShared(background: true);
    await PhotoManager.setIgnorePermissionCheck(true);
    AppTranslations.activate(Get.find<AppSettingsService>().languageCode.value);
  }

  static bool _hiveReady = false;

  static Future<void> _initShared({bool background = false}) async {
    await Get.find<CacheService>().init();
    Get.find<AppSettingsService>().load();
    await AppTranslations.init();
    if (!_hiveReady) {
      Hive.init(p.join((await getApplicationSupportDirectory()).path, 'hive'));
      _hiveReady = true;
    }
    await Get.find<NotificationService>().init(background: background);
  }

  static Future<String> _deviceName() async {
    try {
      final info = DeviceInfoPlugin();
      if (Platform.isIOS) return (await info.iosInfo).name;
      final android = await info.androidInfo;
      return '${android.manufacturer} ${android.model}'.trim();
    } on Object {
      return Platform.isIOS ? 'iPhone' : 'Android';
    }
  }
}
