import 'package:flutter/foundation.dart';
import 'package:get/get.dart';
import 'package:workmanager/workmanager.dart';

import '/core/config/app_binding.dart';
import '/core/services/background/background_scheduler.dart';
import '/core/services/background/background_texts.dart';
import '/data/entity/backup_status_entity.dart';
import '/data/enums/attempt_result.dart';
import '/data/enums/run_kind.dart';
import '/data/repos/backup_repository.dart';
import '/data/repos/reminder_repository.dart';
import '/data/repos/status_repository.dart';

/// Entry point for workmanager tasks (Android WorkManager, iOS BGTaskScheduler). Runs the same
/// [BackupRepository] as the home screen; the repository records `lastAttemptAt/Result`.
@pragma('vm:entry-point')
void callbackDispatcher() {
  Workmanager().executeTask(
    (task, inputData) async {
      try {
        await AppBinding.initBackground();
        final result = await Get.find<BackupRepository>().run(
          kind: BackgroundTasks.isScheduled(task)
              ? RunKind.scheduledBackup
              : RunKind.automaticBackup,
        );
        debugPrint('Background backup $task: ${result.failure ?? 'completed'}');
        // A completed run moves the two-week reminder forward.
        if (result.success) await Get.find<ReminderRepository>().refresh();
      } on Object catch (error) {
        debugPrint('Background backup $task crashed: $error');
      } finally {
        // Scheduled runs are one-off: queue the next slot. iOS processing tasks too.
        await applySavedSchedule(currentTask: task);
      }
      // Always "success": a failed attempt is already recorded and the next slot is queued, so an
      // OS retry would only run a second attempt right away.
      return true;
    },
    // WorkManager stopped the worker (dataSync time budget, constraints lost, …): stop the
    // engine at once and record the attempt as interrupted; the next run resumes from the
    // laptop's offset. If setForeground was refused, workmanager keeps it as a plain worker.
    onTaskStopped: (task, reason) async {
      debugPrint('Background backup $task stopped by the OS: $reason');
      if (!Get.isRegistered<BackupRepository>()) return;
      Get.find<BackupRepository>().interrupt();
      await Get.find<StatusRepository>().recordAttempt(
        LastAttemptEntity(
          at: DateTime.now().toUtc(),
          result: AttemptResult.interrupted,
        ),
      );
    },
  );
}
