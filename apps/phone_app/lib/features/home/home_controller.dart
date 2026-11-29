import 'dart:async';

import 'package:flutter/widgets.dart';
import 'package:get/get.dart';

import '/core/routes/app_routes.dart';
import '/core/services/gallery/gallery_service.dart';
import '/core/services/notifications/notification_service.dart';
import '/core/services/settings/app_settings_service.dart';
import '/core/utils/helper/album_summary.dart';
import '/core/utils/helper/format_helper.dart';
import '/core/utils/string_manager.dart';
import '/data/entity/backup_status_entity.dart';
import '/data/enums/loading_state_enum.dart';
import '/data/enums/run_kind.dart';
import '/data/models/app_failure.dart';
import '/data/repos/app_info_repository.dart';
import '/data/repos/backup_repository.dart';
import '/data/repos/laptop_repository.dart';
import '/data/repos/pairing_repository.dart';
import '/data/repos/reminder_repository.dart';
import '/data/repos/restore_repository.dart';
import '/data/repos/status_repository.dart';
import '/features/home/coverage_card_model.dart';
import '/features/widgets/permission_guide_sheet.dart';
import '/features/widgets/status_chip.dart';
import '/features/widgets/stop_confirm_dialog.dart';

enum LaptopState { checking, online, notFound }

/// A message under the actions, in a status colour.
class HomeNotice {
  const HomeNotice(this.text, this.tone, {this.opensSettings = false});

  final String text;
  final CardTone tone;
  final bool opensSettings;
}

class HomeController extends GetxController with WidgetsBindingObserver {
  HomeController({DateTime Function()? clock, StopConfirm? confirm})
    : _clock = clock ?? DateTime.now,
      _confirm = confirm ?? confirmStop;

  final StopConfirm _confirm;

  final BackupRepository _backup = Get.find<BackupRepository>();
  final StatusRepository _status = Get.find<StatusRepository>();
  final PairingRepository _pairing = Get.find<PairingRepository>();
  final LaptopRepository _laptop = Get.find<LaptopRepository>();
  final GalleryService _gallery = Get.find<GalleryService>();
  final AppSettingsService _settings = Get.find<AppSettingsService>();
  final NotificationService _notifications = Get.find<NotificationService>();
  final AppInfoRepository _appInfo = Get.find<AppInfoRepository>();
  final ReminderRepository _reminder = Get.find<ReminderRepository>();
  final DateTime Function() _clock;

  final Rx<LoadingState> state = LoadingState.idle.obs;
  final Rxn<BackupStatusEntity> status = Rxn<BackupStatusEntity>();
  final Rxn<BackupProgress> progress = Rxn<BackupProgress>();
  final RxBool isRunning = false.obs;
  final Rx<LaptopState> laptopState = LaptopState.checking.obs;
  final Rx<GalleryAccess> galleryAccess = GalleryAccess.full.obs;

  /// Photos and videos created or modified since the snapshot's scan: not checked yet.
  final RxInt changedSinceSnapshot = 0.obs;
  final Rxn<HomeNotice> notice = Rxn<HomeNotice>();

  /// Set when the laptop refused this phone: the page offers "pair again".
  final RxnString pairingProblem = RxnString();

  /// A run another isolate holds (an automatic or scheduled backup, a restore…). While it is
  /// there the backup button is replaced by what it is; polled until it ends.
  final Rxn<HeldRunEntity> otherRun = Rxn<HeldRunEntity>();

  static const Duration otherRunPollInterval = Duration(seconds: 3);
  Timer? _otherRunPoll;

  StreamSubscription<BackupProgress>? _progressSubscription;
  StreamSubscription<void>? _stopSubscription;
  bool _askingToStop = false;

  String get laptopName => _pairing.current?.laptopName ?? '';

  String get languageCode => _settings.languageCode.value;

  CoverageCardModel get card => buildCoverageCard(
    coverage: status.value?.coverage,
    access: galleryAccess.value,
    changedSinceSnapshot: changedSinceSnapshot.value,
    deviceId: _pairing.current?.deviceId,
    certSha256: _pairing.current?.certSha256,
    laptopName: _pairing.current?.laptopName,
    progress: isRunning.value ? progress.value : null,
    lastAttempt: status.value?.lastAttempt,
    languageCode: languageCode,
    now: _clock(),
  );

  @override
  void onInit() {
    super.onInit();
    WidgetsBinding.instance.addObserver(this);
    _progressSubscription = _backup.progress.listen(
      (event) => progress.value = event,
    );
    isRunning.value = _backup.isRunning;
    // «إيقاف» on a progress notification opens the app; the stop is confirmed here.
    _stopSubscription = _notifications.stopRequests.listen(
      (_) => requestStop(),
    );
    unawaited(
      _notifications.takeLaunchStopRequest().then((opened) {
        if (opened) requestStop();
      }),
    );
    unawaited(refreshStatus().then((_) => askGalleryAccessOnce()));
    checkLaptop();
  }

  /// Shows the system photo dialog right away when the app cannot see every photo, once per
  /// install: after that the dialog may no longer appear, and the guide explains the settings.
  Future<void> askGalleryAccessOnce() async {
    if (galleryAccess.value == GalleryAccess.full ||
        _appInfo.galleryAccessAsked) {
      return;
    }
    await _appInfo.markGalleryAccessAsked();
    final before = galleryAccess.value;
    galleryAccess.value = await _gallery.requestAccess();
    if (galleryAccess.value != before) await refreshStatus();
  }

  /// Step-by-step "allow all photos" for this phone's settings.
  Future<void> openPermissionGuide() =>
      showPermissionGuide(languageCode: languageCode);

  /// "All photos and videos", "Only 2 albums"… Rx: updates when the albums page saves.
  String get albumsSummary =>
      albumFilterSummary(_settings.albumFilter.value, languageCode);

  void openAlbums() => Get.toNamed(AppRoutes.albumsRoute);

  /// What is running elsewhere, in words, with how far it got; null when nothing is.
  String? get otherRunText {
    final held = otherRun.value;
    if (held == null) return null;
    final what = switch (held.kind) {
      RunKind.automaticBackup => StringManager.runningAutomatic.tr,
      RunKind.scheduledBackup => StringManager.runningScheduled.tr,
      RunKind.restore => StringManager.runningRestore.tr,
      RunKind.listing => StringManager.runningListing.tr,
      RunKind.manualBackup => StringManager.runningManual.tr,
      null => StringManager.errorAlreadyRunning.tr,
    };
    if (held.filesTotal == 0) return what;
    return '$what ${_progressCount(held.filesDone, held.filesTotal)}';
  }

  /// A backup or restore running elsewhere can be stopped from home (a file listing cannot).
  bool get canStopOtherRun {
    final held = otherRun.value;
    return held != null && held.kind != RunKind.listing;
  }

  /// The backup cut off by closing the app (or stopped in the background), offered with
  /// «كمّل» / «بعدين»; null when there is none or something is running.
  String? get interruptedText {
    final cut = status.value?.interruptedRun;
    if (cut == null || isRunning.value || otherRun.value != null) return null;
    final what = cut.kind == RunKind.manualBackup
        ? StringManager.interruptedManual.tr
        : StringManager.interruptedBackground.tr;
    if (cut.filesTotal == 0) return what;
    return '$what ${_progressCount(cut.filesDone, cut.filesTotal)}';
  }

  String _progressCount(int done, int total) =>
      StringManager.runProgressCount.trParams({
        'done': formatCount(done, languageCode),
        'total': formatCount(total, languageCode),
      });

  /// «كمّل»: a normal backup; files already on the laptop are skipped and a half-sent one
  /// continues from the laptop's offset.
  Future<void> continueInterrupted() => startBackup();

  /// «بعدين».
  Future<void> dismissInterrupted() async {
    await _status.dismissInterruptedRun();
    await refreshStatus();
  }

  /// Reads who holds the run lock (and sweeps a lock left by a closed app, so its backup shows
  /// as interrupted). Polls again while another run is there; stops when it ends.
  Future<void> checkOtherRun() async {
    if (isRunning.value) {
      otherRun.value = null;
      return;
    }
    final before = otherRun.value;
    final held = await _status.currentRun();
    otherRun.value = held;
    if (held != null) {
      _otherRunPoll ??= Timer.periodic(
        otherRunPollInterval,
        (_) => checkOtherRun(),
      );
      return;
    }
    _stopOtherRunPoll();
    // It just ended: its result and coverage are on disk now.
    if (before != null) await refreshStatus();
  }

  void _stopOtherRunPoll() {
    _otherRunPoll?.cancel();
    _otherRunPoll = null;
  }

  @override
  void onClose() {
    WidgetsBinding.instance.removeObserver(this);
    _progressSubscription?.cancel();
    _stopSubscription?.cancel();
    _stopOtherRunPoll();
    super.onClose();
  }

  /// A background run may have finished while the app was away, and the user may have just
  /// allowed photo access in the phone's settings: both are read again.
  @override
  void didChangeAppLifecycleState(AppLifecycleState lifecycle) {
    if (lifecycle == AppLifecycleState.resumed) refreshStatus();
  }

  Future<void> refreshStatus() async {
    if (status.value == null) state.value = LoadingState.loading;
    // First, so a backup cut off by closing the app is recorded before status is read.
    if (!isRunning.value && otherRun.value == null) await checkOtherRun();
    galleryAccess.value = await _gallery.access();
    final result = await _status.read();
    final current = result.data ?? const BackupStatusEntity();
    var changed = 0;
    final snapshot = current.coverage;
    if (snapshot != null && galleryAccess.value != GalleryAccess.denied) {
      try {
        changed = await _gallery.countChangedSince(snapshot.computedAt);
      } on Object catch (error) {
        debugPrint('HomeController: change count failed: $error');
      }
    }
    changedSinceSnapshot.value = changed;
    status.value = current;
    state.value = LoadingState.doneWithData;
  }

  Future<void> checkLaptop() async {
    if (isRunning.value) return;
    laptopState.value = LaptopState.checking;
    final result = await _laptop.connect();
    if (result.success) {
      result.data!.client.close();
      laptopState.value = LaptopState.online;
      return;
    }
    laptopState.value = LaptopState.notFound;
    if (result.failure!.needsPairing) {
      pairingProblem.value = result.getErrorMessage();
    }
  }

  Future<void> startBackup() async {
    if (isRunning.value) return;
    notice.value = null;
    _stopOtherRunPoll();
    otherRun.value = null;
    final access = await _gallery.requestAccess();
    galleryAccess.value = access;
    if (access == GalleryAccess.denied) {
      notice.value = HomeNotice(
        StringManager.errorGalleryDenied.tr,
        CardTone.failed,
        opensSettings: true,
      );
      return;
    }
    isRunning.value = true;
    progress.value = const BackupProgress(stage: BackupStage.scanning);
    await _notifications.requestPermission();
    final timeout = _notifications.runTimeouts.listen(
      (_) => _backup.interrupt(),
    );
    final hasService = await _notifications.showRunNotification(
      channelName: StringManager.notificationChannel.tr,
      title: StringManager.runNotificationTitle.tr,
      body: StringManager.runNotificationBody.tr,
      stopLabel: StringManager.stopAction.tr,
      stoppedTitle: StringManager.noticeBackupStoppedTitle.tr,
      stoppedBody: StringManager.noticeStoppedNoCount.tr,
    );
    try {
      final result = await _backup.run();
      if (result.success) {
        final summary = result.data!;
        laptopState.value = LaptopState.online;
        notice.value = summary.failed > 0
            ? HomeNotice(
                StringManager.itemsFailed.trParams({
                  'count': formatCount(summary.failed, languageCode),
                }),
                CardTone.pending,
              )
            : HomeNotice(StringManager.backupFinished.tr, CardTone.verified);
        // The two weeks count from this backup now.
        unawaited(_reminder.refresh());
      } else {
        await _showFailure(result.failure!);
      }
    } finally {
      unawaited(timeout.cancel());
      await _notifications.hideRunNotification();
      if (!hasService) {
        debugPrint('HomeController: ran without the foreground service');
      }
      isRunning.value = false;
      progress.value = null;
      await refreshStatus();
    }
  }

  void stopBackup() => _backup.cancel();

  /// «إيقاف» on home, or on a progress notification: asks first, then stops whichever run is
  /// going (a backup or restore in this app, or a run in another isolate, which is asked through
  /// the status files and stops within seconds).
  Future<void> requestStop() async {
    if (_askingToStop) return;
    _askingToStop = true;
    try {
      final restore = Get.isRegistered<RestoreRepository>()
          ? Get.find<RestoreRepository>()
          : null;
      if (restore != null && restore.isRunning) {
        if (await _confirm(restore: true)) restore.cancel();
        return;
      }
      if (isRunning.value) {
        if (await _confirm(restore: false)) _backup.cancel();
        return;
      }
      await checkOtherRun();
      final held = otherRun.value;
      if (held == null) return;
      if (!await _confirm(restore: held.kind == RunKind.restore)) return;
      if (await _status.requestStop()) {
        notice.value = HomeNotice(
          StringManager.stopRequested.tr,
          CardTone.pending,
        );
      }
    } finally {
      _askingToStop = false;
    }
  }

  /// Clears the pairing and goes back to the QR scan, saying why.
  Future<void> pairAgain() async {
    final reason = pairingProblem.value;
    await _pairing.unpair();
    Get.offAllNamed(AppRoutes.onboardingRoute, arguments: reason);
  }

  void openRestore() => Get.toNamed(AppRoutes.restoreRoute);

  void openLaptopFiles() => Get.toNamed(AppRoutes.laptopFilesRoute);

  void openSettings() => Get.toNamed(AppRoutes.settingsRoute);

  Future<void> _showFailure(AppFailure failure) async {
    if (failure.kind == FailureKind.alreadyRunning) {
      // Say what is running, and bring the button back when it ends.
      isRunning.value = false;
      await checkOtherRun();
      notice.value = HomeNotice(
        otherRunText ?? failure.messageKey.tr,
        CardTone.pending,
      );
      return;
    }
    if (failure.needsPairing) {
      pairingProblem.value = failure.messageKey.tr;
      laptopState.value = LaptopState.notFound;
      return;
    }
    if (failure.kind == FailureKind.laptopNotFound) {
      laptopState.value = LaptopState.notFound;
    }
    notice.value = HomeNotice(
      failure.messageKey.tr,
      switch (failure.kind) {
        FailureKind.cancelled ||
        FailureKind.interrupted ||
        FailureKind.laptopNotFound => CardTone.pending,
        _ => CardTone.failed,
      },
      opensSettings: failure.kind == FailureKind.galleryDenied,
    );
  }
}
