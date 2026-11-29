import 'package:flutter/widgets.dart';
import 'package:get/get.dart';

import '/core/services/notifications/notification_service.dart';
import '/core/services/notifications/run_notice_rules.dart';
import '/core/utils/helper/format_helper.dart';
import '/core/utils/string_manager.dart';

enum RunActivity { backup, restore }

/// The notifications of a backup or restore run: progress while it runs (with «إيقاف», which
/// opens the app to confirm), then «اكتمل» or «توقّف» when it ends ([noticeFor] decides).
///
/// In-app runs update our `RunService` foreground notification; background runs post their own
/// progress notification from the background isolate. Never throws.
abstract class RunNotifier {
  void progress(
    RunActivity activity, {
    required bool inApp,
    required int done,
    required int total,
  });

  Future<void> ended(
    RunActivity activity, {
    required bool inApp,
    required RunEnd end,
    required int done,
    required int total,
    required int saved,
  });
}

/// The app is in front (resumed). False in a background isolate, which has no UI.
bool appIsInForeground() {
  try {
    return WidgetsBinding.instance.lifecycleState == AppLifecycleState.resumed;
  } on Object {
    return false;
  }
}

class ImpRunNotifier implements RunNotifier {
  ImpRunNotifier(
    this._notifications, {
    required this._languageCode,
    bool Function()? appInForeground,
    ProgressThrottle? throttle,
  }) : _appInForeground = appInForeground ?? appIsInForeground,
       _throttle = throttle ?? ProgressThrottle();

  final NotificationService _notifications;
  final String Function() _languageCode;
  final bool Function() _appInForeground;
  final ProgressThrottle _throttle;

  String _count(int value) => formatCount(value, _languageCode());

  String _progressText(RunActivity activity, int done, int total) =>
      (activity == RunActivity.backup
              ? StringManager.progressSaved
              : StringManager.progressRestored)
          .trParams({'done': _count(done), 'total': _count(total)});

  /// «توقّف النسخ — تم حفظ X من Y. افتح التطبيق للمتابعة.»
  String stoppedBody(RunActivity activity, int done, int total) {
    if (total == 0) return StringManager.noticeStoppedNoCount.tr;
    return (activity == RunActivity.backup
            ? StringManager.noticeBackupStoppedBody
            : StringManager.noticeRestoreStoppedBody)
        .trParams({'done': _count(done), 'total': _count(total)});
  }

  String stoppedTitle(RunActivity activity) => activity == RunActivity.backup
      ? StringManager.noticeBackupStoppedTitle.tr
      : StringManager.noticeRestoreStoppedTitle.tr;

  @override
  void progress(
    RunActivity activity, {
    required bool inApp,
    required int done,
    required int total,
  }) {
    if (total == 0 || !_throttle.take(force: done >= total)) return;
    final body = _progressText(activity, done, total);
    if (inApp) {
      _notifications.updateRunNotification(
        body: body,
        done: done,
        total: total,
        stoppedBody: stoppedBody(activity, done, total),
      );
    } else {
      _notifications.showBackgroundProgress(
        channelName: StringManager.progressChannel.tr,
        title: activity == RunActivity.backup
            ? StringManager.runNotificationTitle.tr
            : StringManager.restoreNotificationTitle.tr,
        body: body,
        done: done,
        total: total,
        stopLabel: StringManager.stopAction.tr,
      );
    }
  }

  @override
  Future<void> ended(
    RunActivity activity, {
    required bool inApp,
    required RunEnd end,
    required int done,
    required int total,
    required int saved,
  }) async {
    if (!inApp) await _notifications.cancelBackgroundProgress();
    final notice = noticeFor(
      end: end,
      inApp: inApp,
      appInForeground: _appInForeground(),
      saved: saved,
    );
    final backup = activity == RunActivity.backup;
    final (String title, String body) = switch (notice) {
      RunNotice.none => ('', ''),
      RunNotice.finished => (
        backup
            ? StringManager.noticeBackupFinishedTitle.tr
            : StringManager.noticeRestoreFinishedTitle.tr,
        (backup
                ? StringManager.noticeBackupFinishedBody
                : StringManager.noticeRestoreFinishedBody)
            .trParams({'count': _count(saved)}),
      ),
      RunNotice.stopped => (
        stoppedTitle(activity),
        stoppedBody(activity, done, total),
      ),
    };
    if (notice == RunNotice.none) return;
    await _notifications.showRunResult(
      channelName: StringManager.resultsChannel.tr,
      title: title,
      body: body,
    );
  }
}
