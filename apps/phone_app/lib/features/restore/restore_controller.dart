import 'dart:async';
import 'dart:io';

import 'package:get/get.dart';
import 'package:memories_core/memories_core.dart';

import '/features/widgets/stop_confirm_dialog.dart';
import '/core/routes/app_routes.dart';
import '/core/services/notifications/notification_service.dart';
import '/core/services/settings/app_settings_service.dart';
import '/core/utils/helper/format_helper.dart';
import '/core/utils/string_manager.dart';
import '/data/enums/loading_state_enum.dart';
import '/data/models/app_failure.dart';
import '/data/repos/pairing_repository.dart';
import '/data/repos/restore_repository.dart';
import '/features/widgets/status_chip.dart';

enum RestorePhase { choosing, running, finished }

class RestoreController extends GetxController {
  RestoreController({bool? isAndroid, StopConfirm? confirm})
    : isAndroid = isAndroid ?? Platform.isAndroid,
      _confirm = confirm ?? confirmStop;

  final StopConfirm _confirm;

  /// photo_manager keeps one album per photo on Android (MediaStore folders).
  final bool isAndroid;

  final RestoreRepository _restore = Get.find<RestoreRepository>();
  final PairingRepository _pairing = Get.find<PairingRepository>();
  final AppSettingsService _settings = Get.find<AppSettingsService>();
  final NotificationService _notifications = Get.find<NotificationService>();

  final Rx<LoadingState> state = LoadingState.idle.obs;
  final RxList<RestoreSource> sources = <RestoreSource>[].obs;
  final Rxn<RestoreSource> selected = Rxn<RestoreSource>();
  final Rx<RestorePhase> phase = RestorePhase.choosing.obs;
  final Rxn<RestoreProgress> progress = Rxn<RestoreProgress>();

  /// Before the first download: the phone's own files being compared.
  final Rxn<RestoreCheckProgress> checking = Rxn<RestoreCheckProgress>();
  final RxnString errorMessage = RxnString();
  final RxnString resultMessage = RxnString();

  /// A limit worth knowing after a restore (Android: first album only).
  final RxnString resultNote = RxnString();
  final Rx<CardTone> resultTone = CardTone.verified.obs;
  final RxBool needsPairing = false.obs;

  StreamSubscription<RestoreProgress>? _subscription;
  StreamSubscription<RestoreCheckProgress>? _checkSubscription;

  String get languageCode => _settings.languageCode.value;

  String countsOf(RestoreSource source) =>
      StringManager.restoreSourceCounts.trParams({
        'photos': formatCount(source.photos, languageCode),
        'videos': formatCount(source.videos, languageCode),
      });

  String get progressText {
    final current = progress.value;
    final check = checking.value;
    if (current == null && check != null) {
      return StringManager.restoreChecking.trParams({
        'done': formatCount(check.done, languageCode),
        'total': formatCount(check.total, languageCode),
      });
    }
    if (current == null) return StringManager.statusConnecting.tr;
    if (current.isWaitingForLaptop) return StringManager.restoreWaiting.tr;
    return StringManager.restoreProgress.trParams({
      'done': formatCount(current.filesDone, languageCode),
      'total': formatCount(current.filesTotal, languageCode),
    });
  }

  @override
  void onInit() {
    super.onInit();
    _subscription = _restore.progress.listen((event) => progress.value = event);
    _checkSubscription = _restore.checking.listen(
      (event) => checking.value = event,
    );
    loadSources();
  }

  @override
  void onClose() {
    _subscription?.cancel();
    _checkSubscription?.cancel();
    super.onClose();
  }

  Future<void> loadSources() async {
    state.value = LoadingState.loading;
    errorMessage.value = null;
    final result = await _restore.loadSources();
    if (!result.success) {
      _fail(result.failure!);
      state.value = LoadingState.hasError;
      return;
    }
    sources.assignAll(result.data!);
    // The phone's own previous backup is the likely choice; otherwise the first one.
    selected.value =
        sources.firstWhereOrNull(
          (source) => source.device.deviceId == _pairing.current?.deviceId,
        ) ??
        sources.firstOrNull;
    state.value = sources.isEmpty
        ? LoadingState.doneWithNoData
        : LoadingState.doneWithData;
  }

  void select(RestoreSource source) => selected.value = source;

  Future<void> startRestore() async {
    final source = selected.value;
    if (source == null || phase.value == RestorePhase.running) return;
    phase.value = RestorePhase.running;
    progress.value = null;
    checking.value = null;
    await _notifications.requestPermission();
    var timedOut = false;
    final timeout = _notifications.runTimeouts.listen((_) {
      timedOut = true;
      _restore.cancel();
    });
    await _notifications.showRunNotification(
      channelName: StringManager.notificationChannel.tr,
      title: StringManager.restoreNotificationTitle.tr,
      body: StringManager.runNotificationBody.tr,
      stopLabel: StringManager.stopAction.tr,
      stoppedTitle: StringManager.noticeRestoreStoppedTitle.tr,
      stoppedBody: StringManager.noticeStoppedNoCount.tr,
    );
    try {
      final result = await _restore.restore(source);
      if (result.success) {
        final summary = result.data!;
        if (summary.failed > 0) {
          resultMessage.value = StringManager.restoreSomeFailed.trParams({
            'count': formatCount(summary.failed, languageCode),
          });
          resultTone.value = CardTone.pending;
        } else {
          resultMessage.value = StringManager.restoreDone.tr;
          resultTone.value = CardTone.verified;
        }
        if (isAndroid && summary.restored > 0) {
          resultNote.value = StringManager.restoreAndroidAlbumNote.tr;
        }
      } else if (timedOut && result.failure!.kind == FailureKind.cancelled) {
        _fail(const AppFailure(FailureKind.interrupted));
      } else {
        _fail(result.failure!);
      }
    } finally {
      unawaited(timeout.cancel());
      await _notifications.hideRunNotification();
      phase.value = RestorePhase.finished;
    }
  }

  void stopRestore() => _restore.cancel();

  /// «إيقاف»: asks first; files already restored stay on the phone.
  Future<void> requestStop() async {
    if (phase.value != RestorePhase.running) return;
    if (await _confirm(restore: true)) _restore.cancel();
  }

  void finish() => Get.offAllNamed(AppRoutes.homeRoute);

  Future<void> pairAgain() async {
    final reason = resultMessage.value ?? errorMessage.value;
    await _pairing.unpair();
    Get.offAllNamed(AppRoutes.onboardingRoute, arguments: reason);
  }

  void _fail(AppFailure failure) {
    final text = failure.kind == FailureKind.cancelled
        ? StringManager.restoreStopped.tr
        : failure.messageKey.tr;
    errorMessage.value = text;
    resultMessage.value = text;
    resultTone.value = failure.kind == FailureKind.cancelled
        ? CardTone.pending
        : CardTone.failed;
    needsPairing.value = failure.needsPairing;
  }
}
