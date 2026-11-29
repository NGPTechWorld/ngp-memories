import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:workmanager/workmanager.dart';

import '/core/services/settings/app_settings_service.dart';
import '/core/utils/helper/schedule_helper.dart';

/// Task names shared by the scheduler and the background entry point. On iOS the task
/// identifiers must also be listed in `BGTaskSchedulerPermittedIdentifiers` (Info.plist) and
/// registered in `AppDelegate.swift`.
abstract class BackgroundTasks {
  static const String automatic = 'com.ngptechworld.memories.auto';

  /// Android re-enqueues a scheduled run from inside the running one; WorkManager's `replace`
  /// would cancel the running worker, so the next slot goes to the other of two names.
  static const String scheduledA = 'com.ngptechworld.memories.scheduled';
  static const String scheduledB = 'com.ngptechworld.memories.scheduled.next';

  static bool isScheduled(String task) =>
      task == scheduledA || task == scheduledB;
}

/// Text for the notifications the OS shows while a background run is active.
class BackgroundTexts {
  const BackgroundTexts({
    required this.channelName,
    required this.runTitle,
    required this.runBody,
    required this.reminderTitle,
    required this.reminderBody,
  });

  final String channelName;
  final String runTitle;
  final String runBody;
  final String reminderTitle;
  final String reminderBody;
}

abstract class BackgroundScheduler {
  /// Makes the OS schedule match [schedule]. [currentTask] is the background task running now,
  /// if any (it is never replaced while it runs).
  ///
  /// [atStartup]: an app start only re-syncs. When the settings are unchanged since the last
  /// apply and a task is pending (or running), nothing is replaced; a missing task is queued with
  /// `keep`. Only a settings change replaces pending work.
  Future<void> apply(
    BackupSchedule schedule,
    BackgroundTexts texts, {
    String? currentTask,
    DateTime? now,
    bool atStartup = false,
  });
}

typedef ReminderScheduler =
    Future<void> Function(DateTime firstSlot, BackgroundTexts texts);
typedef ReminderCanceller = Future<void> Function();

class WorkmanagerBackgroundScheduler implements BackgroundScheduler {
  WorkmanagerBackgroundScheduler({
    required this.scheduleReminder,
    required this.cancelReminder,
    required this.readAppliedSignature,
    required this.writeAppliedSignature,
    Workmanager? workmanager,
    bool? isIOS,
  }) : _workmanager = workmanager ?? Workmanager(),
       _isIOS = isIOS ?? Platform.isIOS;

  /// The settings the OS schedule was last built from (`mode|weekday|minute`).
  final String? Function() readAppliedSignature;
  final Future<void> Function(String signature) writeAppliedSignature;
  final bool _isIOS;

  /// Raised whenever the way work is queued changes, so the first start after an update
  /// replaces work an older version queued (2: no network condition).
  static const int queueVersion = 2;

  static String signatureOf(BackupSchedule schedule) =>
      'v$queueVersion|${schedule.mode.name}|${schedule.weekday}|'
      '${schedule.minuteOfDay}';

  /// Automatic runs check for the laptop hourly; every check rescans the gallery, so more often
  /// would cost battery for little gain.
  static const Duration automaticFrequency = Duration(hours: 1);

  final Workmanager _workmanager;
  final ReminderScheduler scheduleReminder;
  final ReminderCanceller cancelReminder;

  @override
  Future<void> apply(
    BackupSchedule schedule,
    BackgroundTexts texts, {
    String? currentTask,
    DateTime? now,
    bool atStartup = false,
  }) async {
    try {
      final signature = signatureOf(schedule);
      final changed = readAppliedSignature() != signature;
      await _apply(
        schedule,
        texts,
        currentTask,
        now ?? DateTime.now(),
        resync: atStartup && !changed,
      );
      await writeAppliedSignature(signature);
    } on Object catch (error) {
      debugPrint('BackgroundScheduler: could not apply schedule: $error');
    }
  }

  Future<void> _apply(
    BackupSchedule schedule,
    BackgroundTexts texts,
    String? currentTask,
    DateTime now, {
    required bool resync,
  }) async {
    final foreground = ForegroundServiceConfig(
      notificationTitle: texts.runTitle,
      notificationText: texts.runBody,
      notificationChannelName: texts.channelName,
      foregroundServiceType: ForegroundServiceType.dataSync,
    );
    // No network condition: the laptop is reached on the local network, often a phone hotspot
    // or a router with no internet, which Android never counts as "unmetered with internet" (the
    // job would wait forever). A run with no laptop in reach ends at once as laptopNotFound.
    final constraints = Constraints(networkType: NetworkType.notRequired);

    if (schedule.mode != BackupMode.automatic) {
      await _cancelUnlessRunning(BackgroundTasks.automatic, currentTask);
    }
    if (schedule.mode != BackupMode.scheduled) {
      await _cancelUnlessRunning(BackgroundTasks.scheduledA, currentTask);
      await _cancelUnlessRunning(BackgroundTasks.scheduledB, currentTask);
      await cancelReminder();
    }

    switch (schedule.mode) {
      case BackupMode.manual:
        return;
      case BackupMode.automatic:
        if (_isIOS) {
          await _workmanager.registerProcessingTask(
            BackgroundTasks.automatic,
            BackgroundTasks.automatic,
            constraints: Constraints(networkType: NetworkType.connected),
          );
        } else {
          await _workmanager.registerPeriodicTask(
            BackgroundTasks.automatic,
            BackgroundTasks.automatic,
            frequency: automaticFrequency,
            constraints: constraints,
            existingWorkPolicy: resync
                ? ExistingPeriodicWorkPolicy.keep
                : ExistingPeriodicWorkPolicy.update,
            foregroundServiceConfig: foreground,
          );
        }
      case BackupMode.scheduled:
        final slot = nextScheduledSlot(
          now: now,
          weekday: schedule.weekday,
          minuteOfDay: schedule.minuteOfDay,
        );
        final delay = slot.difference(now);
        if (_isIOS) {
          // Best effort: iOS decides when (and whether) to run it, so the reminder is the promise.
          await _workmanager.registerProcessingTask(
            BackgroundTasks.scheduledA,
            BackgroundTasks.scheduledA,
            initialDelay: delay,
            constraints: Constraints(networkType: NetworkType.connected),
          );
          await scheduleReminder(slot, texts);
        } else {
          if (resync && currentTask == null) {
            final pending =
                await _workmanager.isScheduledByUniqueName(
                  BackgroundTasks.scheduledA,
                ) ||
                await _workmanager.isScheduledByUniqueName(
                  BackgroundTasks.scheduledB,
                );
            // Pending or running with the same settings: leave it alone.
            if (pending) return;
          }
          final name = currentTask == BackgroundTasks.scheduledA
              ? BackgroundTasks.scheduledB
              : BackgroundTasks.scheduledA;
          final other = name == BackgroundTasks.scheduledA
              ? BackgroundTasks.scheduledB
              : BackgroundTasks.scheduledA;
          if (!resync) await _cancelUnlessRunning(other, currentTask);
          await _workmanager.registerOneOffTask(
            name,
            name,
            initialDelay: delay,
            constraints: constraints,
            existingWorkPolicy: resync
                ? ExistingWorkPolicy.keep
                : ExistingWorkPolicy.replace,
            foregroundServiceConfig: foreground,
          );
        }
    }
  }

  Future<void> _cancelUnlessRunning(String name, String? currentTask) async {
    if (name == currentTask) return;
    await _workmanager.cancelByUniqueName(name);
  }
}
