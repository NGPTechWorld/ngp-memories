import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:get/get.dart';
import 'package:memories_core/memories_core.dart';
import 'package:phone_app/core/services/gallery/gallery_service.dart';
import 'package:phone_app/core/services/settings/album_filter.dart';
import 'package:phone_app/core/services/settings/app_settings_service.dart';
import 'package:phone_app/core/translations/app_translation.dart';
import 'package:phone_app/data/entity/backup_status_entity.dart';
import 'package:phone_app/data/entity/pairing_entity.dart';
import 'package:phone_app/data/enums/run_kind.dart';
import 'package:phone_app/data/models/app_failure.dart';
import 'package:phone_app/data/models/app_response.dart';
import 'package:phone_app/data/repos/backup_repository.dart';
import 'package:phone_app/data/repos/restore_repository.dart';
import 'package:phone_app/features/home/home_controller.dart';
import 'package:phone_app/features/onboarding/onboarding_controller.dart';
import 'package:phone_app/features/restore/restore_controller.dart';
import 'package:phone_app/features/settings/settings_controller.dart';
import 'package:phone_app/features/splash/splash_controller.dart';
import 'package:phone_app/features/widgets/status_chip.dart';

import '../support/feature_fakes.dart';

void main() {
  late FeatureFakes fakes;

  setUpAll(loadTranslations);
  setUp(() {
    Get.testMode = true;
    AppTranslations.activate('ar');
    fakes = FeatureFakes();
  });
  tearDown(Get.reset);

  group('SplashController', () {
    testWidgets('paired phone goes home, schedule re-synced', (tester) async {
      await pumpRouter(tester);
      await SplashController().route();
      await tester.pumpAndSettle();
      expect(Get.currentRoute, '/home');
      expect(fakes.scheduler.applied, hasLength(1));
      // App start only re-syncs; it must not replace a pending or running worker.
      expect(fakes.scheduler.atStartup, [true]);
    });

    testWidgets('unpaired phone goes to onboarding', (tester) async {
      fakes.pairing.current = null;
      await pumpRouter(tester);
      await SplashController().route();
      await tester.pumpAndSettle();
      expect(Get.currentRoute, '/onboarding');
    });
  });

  group('OnboardingController', () {
    test('no access: the photos step comes after the privacy notice', () async {
      fakes.gallery.accessState = GalleryAccess.denied;
      final controller = OnboardingController()..onInit();
      expect(controller.step.value, OnboardingStep.privacy);
      await controller.acceptPrivacy();
      expect(controller.step.value, OnboardingStep.photos);
    });

    test('full access skips the photos step', () async {
      final controller = OnboardingController()..onInit();
      await controller.acceptPrivacy();
      expect(controller.step.value, OnboardingStep.intro);
    });

    test('allow asks the system dialog; full access moves on', () async {
      fakes.gallery.accessState = GalleryAccess.denied;
      fakes.gallery.grantOnRequest = GalleryAccess.full;
      final controller = OnboardingController()..onInit();
      await controller.acceptPrivacy();
      await controller.allowPhotos();
      expect(fakes.gallery.requests, 1);
      expect(fakes.appInfo.galleryAccessAsked, isTrue);
      expect(controller.step.value, OnboardingStep.intro);
    });

    test('selected photos only: stays and offers the settings guide', () async {
      fakes.gallery.accessState = GalleryAccess.denied;
      fakes.gallery.grantOnRequest = GalleryAccess.limited;
      final controller = OnboardingController()..onInit();
      await controller.acceptPrivacy();
      await controller.allowPhotos();
      expect(controller.step.value, OnboardingStep.photos);
      expect(controller.photosNotAllowed.value, isTrue);

      // Allowed in the phone's settings, then back to the app.
      fakes.gallery.accessState = GalleryAccess.full;
      await controller.recheckPhotos();
      expect(controller.step.value, OnboardingStep.intro);
    });

    test('a wrong code keeps the camera open with the error', () async {
      fakes.pairing.nextPair = const AppResponse.fail(
        AppFailure(FailureKind.invalidQr),
      );
      final controller = OnboardingController()..startScan();
      await controller.onCodeScanned('hello');
      expect(controller.step.value, OnboardingStep.scanning);
      expect(
        controller.errorMessage.value,
        contains('هذا ليس رمز NGP Memories'),
      );
    });

    test('an expired code goes back to the intro', () async {
      fakes.pairing.nextPair = const AppResponse.fail(
        AppFailure(FailureKind.pairingRejected),
      );
      final controller = OnboardingController()..startScan();
      await controller.onCodeScanned('ngpmemories:x');
      expect(controller.step.value, OnboardingStep.intro);
      expect(controller.errorMessage.value, isNotNull);
    });

    test('a good code pairs and offers backup or restore', () async {
      final controller = OnboardingController()..startScan();
      await controller.onCodeScanned('ngpmemories:ok');
      await controller.onCodeScanned('ngpmemories:again');
      expect(controller.step.value, OnboardingStep.paired);
      expect(controller.laptopName.value, 'لابتوب محمد');
      expect(fakes.pairing.scanned, ['ngpmemories:ok']);
    });
  });

  group('HomeController', () {
    testWidgets('asks for every photo once, right away', (tester) async {
      await pumpRouter(tester);
      fakes.gallery.accessState = GalleryAccess.denied;
      fakes.gallery.grantOnRequest = GalleryAccess.full;
      final controller = Get.put(HomeController());
      await tester.pumpAndSettle();
      expect(fakes.gallery.requests, 1);
      expect(fakes.appInfo.galleryAccessAsked, isTrue);
      expect(controller.galleryAccess.value, GalleryAccess.full);
    });

    testWidgets('never asks again once the dialog was shown', (tester) async {
      await pumpRouter(tester);
      fakes.gallery.accessState = GalleryAccess.limited;
      fakes.appInfo.galleryAccessAsked = true;
      Get.put(HomeController());
      await tester.pumpAndSettle();
      expect(fakes.gallery.requests, 0);
    });

    testWidgets('full access asks nothing', (tester) async {
      await pumpRouter(tester);
      Get.put(HomeController());
      await tester.pumpAndSettle();
      expect(fakes.gallery.requests, 0);
      expect(fakes.appInfo.galleryAccessAsked, isFalse);
    });

    testWidgets('back from the phone settings, access is read again', (
      tester,
    ) async {
      await pumpRouter(tester);
      fakes.gallery.accessState = GalleryAccess.denied;
      fakes.appInfo.galleryAccessAsked = true;
      final controller = Get.put(HomeController());
      await tester.pumpAndSettle();
      expect(controller.galleryAccess.value, GalleryAccess.denied);

      fakes.gallery.accessState = GalleryAccess.full;
      controller.didChangeAppLifecycleState(AppLifecycleState.resumed);
      await tester.pumpAndSettle();
      expect(controller.galleryAccess.value, GalleryAccess.full);
    });

    testWidgets('the albums entry shows the choice and opens albums', (
      tester,
    ) async {
      await pumpRouter(tester);
      final controller = Get.put(HomeController());
      await tester.pumpAndSettle();
      expect(controller.albumsSummary, 'كل الصور والفيديوهات');
      await fakes.settings.setAlbumFilter(
        const AlbumFilter(mode: AlbumFilterMode.except, albums: {'WhatsApp'}),
      );
      expect(controller.albumsSummary, contains('١'));
      controller.openAlbums();
      await tester.pumpAndSettle();
      expect(Get.currentRoute, '/albums');
    });

    group('another run', () {
      testWidgets('a background backup says what it is and how far', (
        tester,
      ) async {
        await pumpRouter(tester);
        fakes.status.held = const HeldRunEntity(
          kind: RunKind.automaticBackup,
          filesDone: 3,
          filesTotal: 10,
        );
        final controller = Get.put(HomeController());
        await tester.pump();
        expect(controller.otherRunText, contains('تلقائي'));
        expect(controller.otherRunText, contains('٣ من ١٠'));

        // It finishes: polling notices and the backup button is back.
        fakes.status.held = null;
        await tester.pump(HomeController.otherRunPollInterval);
        await tester.pump();
        expect(controller.otherRunText, isNull);
        controller.onClose();
      });

      testWidgets('each kind has its own words', (tester) async {
        await pumpRouter(tester);
        final controller = Get.put(HomeController());
        await tester.pump();
        String textFor(RunKind? kind) {
          controller.otherRun.value = HeldRunEntity(kind: kind);
          return controller.otherRunText!;
        }

        expect(textFor(RunKind.scheduledBackup), contains('مجدول'));
        expect(textFor(RunKind.restore), contains('استرجاع'));
        expect(textFor(RunKind.manualBackup), contains('نسخ'));
        expect(textFor(RunKind.listing), contains('الحاسوب'));
        expect(textFor(null), 'يوجد نسخ أو استرجاع قيد التشغيل الآن.');
        controller.otherRun.value = null;
      });

      testWidgets('pressing backup while one runs says which one', (
        tester,
      ) async {
        await pumpRouter(tester);
        final controller = Get.put(HomeController());
        await tester.pump();
        fakes.backup.next = const AppResponse.fail(
          AppFailure(FailureKind.alreadyRunning),
        );
        fakes.status.held = const HeldRunEntity(kind: RunKind.scheduledBackup);
        await controller.startBackup();
        expect(controller.notice.value!.text, contains('مجدول'));
        fakes.status.held = null;
        await tester.pump(HomeController.otherRunPollInterval);
        controller.onClose();
      });
    });

    group('a backup cut off when the app was closed', () {
      InterruptedRunEntity cut(RunKind kind) => InterruptedRunEntity(
        kind: kind,
        at: DateTime.utc(2026, 11, 29, 10),
        filesDone: 600,
        filesTotal: 1200,
      );

      testWidgets('is offered with how far it got', (tester) async {
        await pumpRouter(tester);
        fakes.status.status = BackupStatusEntity(
          interruptedRun: cut(RunKind.manualBackup),
        );
        final controller = Get.put(HomeController());
        await tester.pump();
        expect(controller.interruptedText, contains('عندما أُغلق التطبيق'));
        expect(controller.interruptedText, contains('٦٠٠ من ١٢٠٠'));
      });

      testWidgets('a background one says so', (tester) async {
        await pumpRouter(tester);
        fakes.status.status = BackupStatusEntity(
          interruptedRun: cut(RunKind.scheduledBackup),
        );
        final controller = Get.put(HomeController());
        await tester.pump();
        expect(controller.interruptedText, contains('في الخلفية'));
      });

      testWidgets('«متابعة» starts a backup', (tester) async {
        await pumpRouter(tester);
        fakes.status.status = BackupStatusEntity(
          interruptedRun: cut(RunKind.manualBackup),
        );
        final controller = Get.put(HomeController());
        await tester.pump();
        await controller.continueInterrupted();
        expect(fakes.backup.runs, 1);
        expect(fakes.backup.lastKind, RunKind.manualBackup);
      });

      testWidgets('«لاحقًا» dismisses it', (tester) async {
        await pumpRouter(tester);
        fakes.status.status = BackupStatusEntity(
          interruptedRun: cut(RunKind.manualBackup),
        );
        final controller = Get.put(HomeController());
        await tester.pump();
        await controller.dismissInterrupted();
        expect(fakes.status.dismissed, 1);
        expect(controller.interruptedText, isNull);
      });
    });

    testWidgets('a finished backup shows the done notice', (tester) async {
      await pumpRouter(tester);
      final controller = Get.put(HomeController());
      await tester.pump();
      await controller.startBackup();
      expect(fakes.backup.runs, 1);
      expect(controller.notice.value!.text, 'اكتمل النسخ.');
      expect(controller.isRunning.value, isFalse);
      // The two-week reminder counts from this backup now.
      expect(fakes.reminder.refreshes, 1);
      expect(fakes.notifications.shown, 1);
      expect(fakes.notifications.hidden, 1);
      expect(fakes.status.reads, greaterThanOrEqualTo(2));
    });

    testWidgets('laptop not found is said honestly', (tester) async {
      await pumpRouter(tester);
      fakes.backup.next = const AppResponse.fail(
        AppFailure(FailureKind.laptopNotFound),
      );
      final controller = Get.put(HomeController());
      await controller.startBackup();
      expect(controller.laptopState.value, LaptopState.notFound);
      expect(controller.notice.value!.text, startsWith('لم نعثر على الحاسوب'));
      expect(controller.notice.value!.tone, CardTone.pending);
    });

    testWidgets('certificate mismatch asks to pair again', (tester) async {
      await pumpRouter(tester);
      fakes.backup.next = const AppResponse.fail(
        AppFailure(FailureKind.notYourLaptop),
      );
      final controller = Get.put(HomeController());
      await controller.startBackup();
      expect(controller.pairingProblem.value, contains('هذا ليس حاسوبك'));
      await controller.pairAgain();
      await tester.pumpAndSettle();
      expect(fakes.pairing.current, isNull);
      expect(Get.currentRoute, '/onboarding');
    });

    testWidgets('disk full is an error, not a success', (tester) async {
      await pumpRouter(tester);
      fakes.backup.next = const AppResponse.fail(
        AppFailure(FailureKind.laptopDiskFull),
      );
      final controller = Get.put(HomeController());
      await controller.startBackup();
      expect(controller.notice.value!.tone, CardTone.failed);
      expect(controller.notice.value!.text, startsWith('امتلأت مساحة الحاسوب'));
    });

    testWidgets('denied photos: no run, a way to settings', (tester) async {
      await pumpRouter(tester);
      fakes.gallery.accessState = GalleryAccess.denied;
      final controller = Get.put(HomeController());
      await controller.startBackup();
      expect(fakes.backup.runs, 0);
      expect(controller.notice.value!.opensSettings, isTrue);
    });

    testWidgets('an unknown token found on open asks to pair again', (
      tester,
    ) async {
      await pumpRouter(tester);
      fakes.laptop.failure = const AppFailure(FailureKind.notPaired);
      final controller = Get.put(HomeController());
      await controller.checkLaptop();
      expect(controller.pairingProblem.value, isNotNull);
    });

    BackupStatusEntity safeStatus() => BackupStatusEntity(
      coverage: CoverageSnapshotEntity(
        kind: CoverageKind.allSafe,
        remainingPhotos: 0,
        remainingVideos: 0,
        limitedAccess: false,
        computedAt: DateTime.utc(2026, 11, 28, 10),
        deviceId: pairedLaptop.deviceId,
        certSha256: pairedLaptop.certSha256,
      ),
    );

    testWidgets('all safe on refresh when nothing changed', (tester) async {
      await pumpRouter(tester);
      fakes.status.status = safeStatus();
      final controller = Get.put(HomeController());
      await controller.refreshStatus();
      expect(controller.card.showCheck, isTrue);
      expect(fakes.gallery.changedAskedSince, DateTime.utc(2026, 11, 28, 10));
    });

    testWidgets('new photos since the snapshot: no check on refresh', (
      tester,
    ) async {
      await pumpRouter(tester);
      fakes.status.status = safeStatus();
      fakes.gallery.changedCount = 4;
      final controller = Get.put(HomeController());
      await controller.refreshStatus();
      expect(controller.changedSinceSnapshot.value, 4);
      expect(controller.card.showCheck, isFalse);
      expect(controller.card.notes.join(), contains('٤'));
    });

    testWidgets('access revoked since the snapshot: no check on resume', (
      tester,
    ) async {
      await pumpRouter(tester);
      fakes.status.status = safeStatus();
      final controller = Get.put(HomeController());
      await controller.refreshStatus();
      expect(controller.card.showCheck, isTrue);
      fakes.gallery.accessState = GalleryAccess.denied;
      controller.didChangeAppLifecycleState(AppLifecycleState.resumed);
      await tester.pump();
      expect(controller.galleryAccess.value, GalleryAccess.denied);
      expect(controller.card.showCheck, isFalse);
    });

    testWidgets('a snapshot from the previous pairing is ignored', (
      tester,
    ) async {
      await pumpRouter(tester);
      fakes.status.status = safeStatus();
      fakes.pairing.current = const PairingEntity(
        deviceId: 'new-device',
        deviceToken: 't',
        laptopName: 'n',
        certSha256: 'cert',
        host: 'h',
        port: 1,
      );
      final controller = Get.put(HomeController());
      await controller.refreshStatus();
      expect(controller.card.showCheck, isFalse);
      expect(controller.card.headline, contains('لا توجد بعد نسخة'));
    });

    testWidgets('a foreground-service timeout interrupts the run', (
      tester,
    ) async {
      await pumpRouter(tester);
      fakes.backup.gate = Completer<void>();
      final controller = Get.put(HomeController());
      final run = controller.startBackup();
      await tester.pump();
      fakes.notifications.timeouts.add(null);
      await tester.pump();
      await run;
      expect(fakes.backup.interrupted, isTrue);
      expect(controller.notice.value!.text, startsWith('أوقف أندرويد النسخ'));
      expect(controller.notice.value!.tone, CardTone.pending);
      expect(fakes.notifications.hidden, 1);
    });

    testWidgets('progress events reach the card', (tester) async {
      await pumpRouter(tester);
      final controller = Get.put(HomeController());
      controller.isRunning.value = true;
      fakes.backup.controller.add(
        const BackupProgress(
          stage: BackupStage.uploading,
          filesDone: 1,
          filesTotal: 4,
        ),
      );
      await tester.pump();
      expect(controller.card.statusLabel, 'جارٍ النسخ');
      expect(controller.card.statusText, contains('١ من أصل ٤'));
    });
  });

  group('RestoreController', () {
    RestoreSource source(String id, String name) => RestoreSource(
      device: DeviceInfo(deviceId: id, deviceName: name, platform: 'android'),
      items: const [],
      photos: 3,
      videos: 1,
    );

    test('lists sources and preselects this phone', () async {
      fakes.restore.sources = AppResponse.ok([
        source('other', 'Galaxy'),
        source('dev-1', 'Pixel'),
      ]);
      final controller = RestoreController();
      await controller.loadSources();
      expect(controller.sources, hasLength(2));
      expect(controller.selected.value!.device.deviceId, 'dev-1');
      expect(controller.countsOf(controller.sources.first), '٣ صورة · ١ فيديو');
    });

    test(
      'before downloading, it says it is comparing with the phone',
      () async {
        final controller = RestoreController()..onInit();
        addTearDown(controller.onClose);
        fakes.restore.checkController.add(
          const RestoreCheckProgress(done: 2, total: 5),
        );
        await pumpEventQueue();
        expect(controller.progressText, contains('٢'));
        expect(controller.progressText, contains('٥'));
        expect(controller.progressText, contains('نقارن'));
      },
    );

    test('a finished restore says the brand sentence', () async {
      fakes.restore.sources = AppResponse.ok([source('dev-1', 'Pixel')]);
      final controller = RestoreController(isAndroid: true);
      await controller.loadSources();
      await controller.startRestore();
      expect(controller.phase.value, RestorePhase.finished);
      expect(controller.resultNote.value, contains('ألبوم واحد'));
      expect(
        controller.resultMessage.value,
        'استرجعنا صورك وفيديوهاتك وألبوماتك إلى هذا الهاتف.',
      );
      expect(fakes.restore.restoredFrom!.device.deviceId, 'dev-1');
    });

    test('phone storage full', () async {
      fakes.restore.sources = AppResponse.ok([source('dev-1', 'Pixel')]);
      fakes.restore.next = const AppResponse.fail(
        AppFailure(FailureKind.phoneStorageFull),
      );
      final controller = RestoreController();
      await controller.loadSources();
      await controller.startRestore();
      expect(controller.resultMessage.value, startsWith('امتلأت مساحة الهاتف'));
      expect(controller.resultTone.value, CardTone.failed);
    });

    test('empty library and laptop errors', () async {
      final controller = RestoreController();
      await controller.loadSources();
      expect(controller.sources, isEmpty);
      fakes.restore.sources = const AppResponse.fail(
        AppFailure(FailureKind.notYourLaptop),
      );
      await controller.loadSources();
      expect(controller.needsPairing.value, isTrue);
    });
  });

  group('SettingsController', () {
    test('defaults to manual, Thursday 9:00 PM', () {
      final controller = SettingsController(isIOS: false);
      expect(controller.mode.value, BackupMode.manual);
      expect(controller.weekday.value, DateTime.thursday);
      expect(controller.timeLabel, '٩:٠٠ م');
      expect(controller.weekdayLabel(DateTime.thursday), 'الخميس');
    });

    test('changing mode, day and time saves and reschedules', () async {
      final controller = SettingsController(isIOS: true);
      await controller.setMode(BackupMode.scheduled);
      await controller.setWeekday(DateTime.friday);
      await controller.setTime(const TimeOfDay(hour: 8, minute: 30));
      final last = fakes.scheduler.applied.last;
      expect(last.mode, BackupMode.scheduled);
      expect(last.weekday, DateTime.friday);
      expect(last.minuteOfDay, 8 * 60 + 30);
      expect(fakes.cache.values['kBackupMode'], 'scheduled');
      expect(fakes.scheduler.atStartup, everyElement(isFalse));
    });

    test(
      'the two-week reminder is on by default and can be switched off',
      () async {
        final controller = SettingsController(isIOS: false);
        expect(controller.inactivityReminder.value, isTrue);
        await controller.setInactivityReminder(false);
        expect(fakes.cache.values['kInactivityReminder'], isFalse);
        expect(fakes.reminder.refreshes, 1);
        await controller.setInactivityReminder(true);
        expect(fakes.reminder.refreshes, 2);
      },
    );

    testWidgets('unpair stops background runs and forgets the laptop', (
      tester,
    ) async {
      await pumpRouter(tester);
      final controller = SettingsController(isIOS: false);
      await controller.setMode(BackupMode.automatic);
      await controller.unpair();
      await tester.pumpAndSettle();
      expect(fakes.scheduler.applied.last.mode, BackupMode.manual);
      expect(fakes.pairing.current, isNull);
      expect(Get.currentRoute, '/onboarding');
    });
  });
}
