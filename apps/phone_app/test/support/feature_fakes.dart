import 'dart:async';
import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:get/get.dart';
import 'package:memories_core/memories_core.dart';
import 'package:phone_app/core/routes/app_routes.dart';
import 'package:phone_app/core/services/background/background_scheduler.dart';
import 'package:phone_app/core/services/device/device_profile_service.dart';
import 'package:phone_app/core/services/gallery/gallery_service.dart';
import 'package:phone_app/core/services/notifications/notification_service.dart';
import 'package:phone_app/core/services/settings/app_settings_service.dart';
import 'package:phone_app/core/themes/theme_manager.dart';
import 'package:phone_app/core/translations/app_translation.dart';
import 'package:phone_app/core/utils/helper/permission_guide.dart';
import 'package:phone_app/data/entity/backup_status_entity.dart';
import 'package:phone_app/data/entity/pairing_entity.dart';
import 'package:phone_app/data/enums/attempt_result.dart';
import 'package:phone_app/data/enums/run_kind.dart';
import 'package:phone_app/data/models/app_failure.dart';
import 'package:phone_app/data/models/app_response.dart';
import 'package:phone_app/data/repos/app_info_repository.dart';
import 'package:phone_app/data/repos/backup_repository.dart';
import 'package:phone_app/data/repos/reminder_repository.dart';
import 'package:phone_app/data/repos/laptop_repository.dart';
import 'package:phone_app/data/repos/pairing_repository.dart';
import 'package:phone_app/data/repos/restore_repository.dart';
import 'package:phone_app/data/repos/status_repository.dart';

import 'fakes.dart';

const pairedLaptop = PairingEntity(
  deviceId: 'dev-1',
  deviceToken: 'token',
  laptopName: 'لابتوب محمد',
  certSha256: 'cert',
  host: '192.168.1.10',
  port: 4433,
);

Future<void> loadTranslations([String lang = 'ar']) async {
  TestWidgetsFlutterBinding.ensureInitialized();
  await AppTranslations.init();
  AppTranslations.activate(lang);
}

class FakePairingRepository implements PairingRepository {
  FakePairingRepository({this.current});

  @override
  PairingEntity? current;
  AppResponse<PairingEntity>? nextPair;
  final List<String> scanned = [];

  @override
  Future<AppResponse<PairingEntity>> pairWithCode(String qrText) async {
    scanned.add(qrText);
    final result = nextPair ?? const AppResponse.ok(pairedLaptop);
    if (result.success) current = result.data;
    return result;
  }

  @override
  Future<AppResponse<void>> unpair() async {
    current = null;
    return const AppResponse.ok(null);
  }

  @override
  Future<AppResponse<void>> updateAddress(String host, int port) async =>
      const AppResponse.ok(null);
}

class FakeLaptopRepository implements LaptopRepository {
  AppFailure? failure;

  @override
  Future<AppResponse<LaptopConnection>> connect() async {
    if (failure != null) return AppResponse.fail(failure!);
    return AppResponse.ok(
      LaptopConnection(
        client: MemoriesClient(
          baseUri: Uri.parse('https://127.0.0.1:1'),
          certSha256: 'cert',
        ),
        host: '127.0.0.1',
        port: 1,
        ping: const PingResponse(laptopName: 'Laptop', libraryReady: true),
        pairing: pairedLaptop,
      ),
    );
  }
}

class FakeStatusRepository implements StatusRepository {
  BackupStatusEntity status = const BackupStatusEntity();
  int reads = 0;

  @override
  Future<AppResponse<BackupStatusEntity>> read() async {
    reads++;
    return AppResponse.ok(status);
  }

  @override
  Future<AppResponse<void>> recordAttempt(LastAttemptEntity attempt) async =>
      const AppResponse.ok(null);

  @override
  Future<AppResponse<void>> saveCoverage(
    CoverageSnapshotEntity coverage,
  ) async => const AppResponse.ok(null);

  int clears = 0;

  @override
  Future<AppResponse<void>> clear() async {
    clears++;
    status = const BackupStatusEntity();
    return const AppResponse.ok(null);
  }

  /// What `currentRun()` answers (a background task, a restore…); null = nothing running.
  HeldRunEntity? held;
  int dismissed = 0;

  @override
  Future<RunLock?> acquireLock({RunKind kind = RunKind.manualBackup}) async =>
      held == null ? _FakeLock() : null;

  @override
  Future<HeldRunEntity?> currentRun() async => held;

  /// Stop requests sent to a run in another isolate.
  int stopRequests = 0;

  @override
  Future<bool> requestStop() async {
    if (held == null) return false;
    stopRequests++;
    return true;
  }

  @override
  Future<AppResponse<void>> dismissInterruptedRun() async {
    dismissed++;
    status = BackupStatusEntity(
      lastAttempt: status.lastAttempt,
      lastSuccessAt: status.lastSuccessAt,
      coverage: status.coverage,
    );
    return const AppResponse.ok(null);
  }
}

class _FakeLock implements RunLock {
  @override
  String get owner => 'fake';

  @override
  Future<void> heartbeat() async {}

  @override
  Future<void> reportProgress(int filesDone, int filesTotal) async {}

  @override
  Future<bool> stopRequested() async => false;

  @override
  Future<void> release() async {}
}

class FakeBackupRepository implements BackupRepository {
  final StreamController<BackupProgress> controller =
      StreamController.broadcast();
  AppResponse<BackupRunSummary> next = const AppResponse.ok(
    BackupRunSummary(
      result: AttemptResult.completed,
      coverage: null,
      uploaded: 1,
      failed: 0,
    ),
  );
  int runs = 0;
  bool cancelled = false;

  @override
  bool isRunning = false;

  @override
  Stream<BackupProgress> get progress => controller.stream;

  @override
  void cancel() => cancelled = true;

  bool interrupted = false;

  /// Completes the next run; null runs complete at once.
  Completer<void>? gate;

  @override
  void interrupt() {
    interrupted = true;
    gate?.complete();
  }

  RunKind? lastKind;

  @override
  Future<AppResponse<BackupRunSummary>> run({
    RunKind kind = RunKind.manualBackup,
  }) async {
    runs++;
    lastKind = kind;
    await gate?.future;
    if (interrupted) {
      return const AppResponse.fail(AppFailure(FailureKind.interrupted));
    }
    return next;
  }
}

class FakeRestoreRepository implements RestoreRepository {
  final StreamController<RestoreProgress> controller =
      StreamController.broadcast();
  AppResponse<List<RestoreSource>> sources = const AppResponse.ok([]);
  AppResponse<RestoreSummary> next = const AppResponse.ok(
    RestoreSummary(restored: 2, failed: 0),
  );
  RestoreSource? restoredFrom;

  final StreamController<RestoreCheckProgress> checkController =
      StreamController.broadcast();

  @override
  Stream<RestoreProgress> get progress => controller.stream;

  @override
  Stream<RestoreCheckProgress> get checking => checkController.stream;

  @override
  bool isRunning = false;

  bool cancelled = false;

  @override
  void cancel() => cancelled = true;

  @override
  Future<AppResponse<List<RestoreSource>>> loadSources() async => sources;

  /// Holds the next restore open until completed; null restores complete at once.
  Completer<void>? gate;

  @override
  Future<AppResponse<RestoreSummary>> restore(RestoreSource source) async {
    restoredFrom = source;
    await gate?.future;
    return next;
  }
}

class FakeNotificationService extends NotificationService {
  int shown = 0;
  int hidden = 0;

  @override
  Future<void> init({bool background = false}) async {}

  @override
  Future<bool> requestPermission() async => true;

  final StreamController<void> timeouts = StreamController.broadcast();

  @override
  Stream<void> get runTimeouts => timeouts.stream;

  String? stopLabel;

  @override
  Future<bool> showRunNotification({
    required String channelName,
    required String title,
    required String body,
    String? stopLabel,
    String? stoppedTitle,
    String? stoppedBody,
  }) async {
    shown++;
    this.stopLabel = stopLabel;
    return true;
  }

  /// «إيقاف» tapped on a notification.
  final StreamController<void> stops = StreamController.broadcast();

  @override
  Stream<void> get stopRequests => stops.stream;

  bool launchedByStop = false;

  @override
  Future<bool> takeLaunchStopRequest() async {
    final taken = launchedByStop;
    launchedByStop = false;
    return taken;
  }

  @override
  Future<void> hideRunNotification() async => hidden++;

  DateTime? inactivityAt;
  int inactivityCancels = 0;

  @override
  Future<void> scheduleInactivityReminder({
    required DateTime at,
    required String channelName,
    required String title,
    required String body,
  }) async => inactivityAt = at;

  @override
  Future<void> cancelInactivityReminder() async {
    inactivityCancels++;
    inactivityAt = null;
  }
}

class FakeReminderRepository implements ReminderRepository {
  int refreshes = 0;

  @override
  Future<void> refresh() async => refreshes++;
}

class FakeScheduler implements BackgroundScheduler {
  final List<BackupSchedule> applied = [];
  final List<bool> atStartup = [];

  @override
  Future<void> apply(
    BackupSchedule schedule,
    BackgroundTexts texts, {
    String? currentTask,
    DateTime? now,
    bool atStartup = false,
  }) async {
    applied.add(schedule);
    this.atStartup.add(atStartup);
  }
}

class FakeAppInfoRepository implements AppInfoRepository {
  /// When set, every document reads as this text.
  String? text;
  bool legalFails = false;

  @override
  bool privacyNoticeSeen = false;

  @override
  Future<AppResponse<String>> legalText(
    LegalDocument document,
    String languageCode,
  ) async {
    if (legalFails) {
      return const AppResponse.fail(AppFailure(FailureKind.unexpected));
    }
    return AppResponse.ok(text ?? '# ${document.name}:$languageCode');
  }

  @override
  Future<AppResponse<String>> version() async => const AppResponse.ok('1.0.0');

  @override
  Future<AppResponse<void>> markPrivacyNoticeSeen() async {
    privacyNoticeSeen = true;
    return const AppResponse.ok(null);
  }

  @override
  bool galleryAccessAsked = false;

  @override
  Future<AppResponse<void>> markGalleryAccessAsked() async {
    galleryAccessAsked = true;
    return const AppResponse.ok(null);
  }
}

class FakeGalleryAccess extends FakeGallery {
  FakeGalleryAccess() : super(Directory.systemTemp);

  /// Times the system permission dialog was asked for.
  int requests = 0;

  /// What the dialog grants; [accessState] becomes it.
  GalleryAccess? grantOnRequest;

  @override
  Future<GalleryAccess> requestAccess() async {
    requests++;
    final granted = grantOnRequest;
    if (granted != null) accessState = granted;
    return accessState;
  }
}

/// Always the same guide, without asking the platform.
class FakeDeviceProfileService implements DeviceProfileService {
  PermissionGuideFamily family = PermissionGuideFamily.xiaomi;

  @override
  Future<PermissionGuideFamily> guideFamily() async => family;
}

/// Registers every fake the controllers find, returning them for assertions.
class FeatureFakes {
  FeatureFakes() {
    Get.put<AppSettingsService>(settings);
    Get.put<PairingRepository>(pairing);
    Get.put<LaptopRepository>(laptop);
    Get.put<StatusRepository>(status);
    Get.put<BackupRepository>(backup);
    Get.put<RestoreRepository>(restore);
    Get.put<NotificationService>(notifications);
    Get.put<BackgroundScheduler>(scheduler);
    Get.put<GalleryService>(gallery);
    Get.put<AppInfoRepository>(appInfo);
    Get.put<DeviceProfileService>(device);
    Get.put<ReminderRepository>(reminder);
  }

  final cache = MemoryCacheService();
  late final settings = AppSettingsService(cache)..load();
  final pairing = FakePairingRepository(current: pairedLaptop);
  final laptop = FakeLaptopRepository();
  final status = FakeStatusRepository();
  final backup = FakeBackupRepository();
  final restore = FakeRestoreRepository();
  final notifications = FakeNotificationService();
  final scheduler = FakeScheduler();
  final gallery = FakeGalleryAccess();
  final appInfo = FakeAppInfoRepository();
  final device = FakeDeviceProfileService();
  final reminder = FakeReminderRepository();
}

/// A GetMaterialApp whose routes are placeholders, so controllers can navigate in tests.
Future<void> pumpRouter(WidgetTester tester, {String lang = 'ar'}) async {
  Widget page(String name) => Scaffold(body: Text('route:$name'));
  await tester.pumpWidget(
    GetMaterialApp(
      translations: AppTranslations(),
      locale: Locale(lang),
      supportedLocales: AppTranslations.supportedLocales,
      localizationsDelegates: const [
        GlobalMaterialLocalizations.delegate,
        GlobalWidgetsLocalizations.delegate,
        GlobalCupertinoLocalizations.delegate,
      ],
      theme: ThemeManager.light(lang),
      initialRoute: '/start',
      getPages: [
        GetPage(name: '/start', page: () => page('/start')),
        for (final route in [
          AppRoutes.splashRoute,
          AppRoutes.onboardingRoute,
          AppRoutes.homeRoute,
          AppRoutes.restoreRoute,
          AppRoutes.settingsRoute,
          AppRoutes.laptopFilesRoute,
          AppRoutes.legalRoute,
          AppRoutes.albumsRoute,
        ])
          GetPage(name: route, page: () => page(route)),
      ],
    ),
  );
}
