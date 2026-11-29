import 'package:flutter_test/flutter_test.dart';
import 'package:phone_app/core/services/background/background_scheduler.dart';
import 'package:phone_app/core/services/settings/app_settings_service.dart';
import 'package:workmanager/workmanager.dart';

/// Records every Workmanager call by name and named arguments.
class RecordingWorkmanager implements Workmanager {
  final List<(String, List<Object?>, Map<Symbol, Object?>)> calls = [];
  final Set<String> pending = {};

  @override
  Future<bool> isScheduledByUniqueName(String uniqueName) async {
    calls.add(('isScheduledByUniqueName', [uniqueName], const {}));
    return pending.contains(uniqueName);
  }

  @override
  dynamic noSuchMethod(Invocation invocation) {
    calls.add((
      invocation.memberName
          .toString()
          .replaceAll('Symbol("', '')
          .replaceAll('")', ''),
      invocation.positionalArguments,
      invocation.namedArguments,
    ));
    return Future<void>.value();
  }

  Iterable<String> get names => calls.map((c) => c.$1);
}

void main() {
  const texts = BackgroundTexts(
    channelName: 'c',
    runTitle: 't',
    runBody: 'b',
    reminderTitle: 'rt',
    reminderBody: 'rb',
  );
  late RecordingWorkmanager workmanager;
  late List<DateTime> reminders;
  late int cancelledReminders;
  late WorkmanagerBackgroundScheduler scheduler;
  String? signature;

  setUp(() {
    workmanager = RecordingWorkmanager();
    reminders = [];
    cancelledReminders = 0;
    signature = null;
    scheduler = WorkmanagerBackgroundScheduler(
      workmanager: workmanager,
      scheduleReminder: (slot, _) async => reminders.add(slot),
      cancelReminder: () async => cancelledReminders++,
      readAppliedSignature: () => signature,
      writeAppliedSignature: (value) async => signature = value,
      isIOS: false,
    );
  });

  const scheduled = BackupSchedule(mode: BackupMode.scheduled);
  final saturday = DateTime(2026, 11, 28, 12);

  group('at app start', () {
    test('same settings and a pending worker: nothing is replaced', () async {
      await scheduler.apply(scheduled, texts, now: saturday);
      workmanager.calls.clear();
      workmanager.pending.add(BackgroundTasks.scheduledA);
      await scheduler.apply(scheduled, texts, now: saturday, atStartup: true);
      expect(workmanager.names, isNot(contains('registerOneOffTask')));
      expect(
        workmanager.calls.where(
          (c) =>
              c.$1 == 'cancelByUniqueName' &&
              c.$2.first != BackgroundTasks.automatic,
        ),
        isEmpty,
      );
    });

    test('a running scheduled worker (the .next name) is left alone', () async {
      await scheduler.apply(scheduled, texts, now: saturday);
      workmanager.calls.clear();
      workmanager.pending.add(BackgroundTasks.scheduledB);
      await scheduler.apply(scheduled, texts, now: saturday, atStartup: true);
      expect(workmanager.names, isNot(contains('registerOneOffTask')));
    });

    test('same settings, nothing pending: queued with keep', () async {
      await scheduler.apply(scheduled, texts, now: saturday);
      workmanager.calls.clear();
      await scheduler.apply(scheduled, texts, now: saturday, atStartup: true);
      final call = workmanager.calls.firstWhere(
        (c) => c.$1 == 'registerOneOffTask',
      );
      expect(call.$3[#existingWorkPolicy], ExistingWorkPolicy.keep);
    });

    test('settings changed since the last apply: replaced', () async {
      await scheduler.apply(
        const BackupSchedule(mode: BackupMode.scheduled, weekday: 1),
        texts,
        now: saturday,
      );
      workmanager.calls.clear();
      workmanager.pending.add(BackgroundTasks.scheduledA);
      await scheduler.apply(scheduled, texts, now: saturday, atStartup: true);
      final call = workmanager.calls.firstWhere(
        (c) => c.$1 == 'registerOneOffTask',
      );
      expect(call.$3[#existingWorkPolicy], ExistingWorkPolicy.replace);
    });

    test(
      'work queued by an older version (old signature) is replaced at start',
      () async {
        // 1.0.0 signed without a version and queued its work behind a network condition.
        signature = 'scheduled|4|1260';
        workmanager.pending.add(BackgroundTasks.scheduledA);
        await scheduler.apply(scheduled, texts, now: saturday, atStartup: true);
        final call = workmanager.calls.firstWhere(
          (c) => c.$1 == 'registerOneOffTask',
        );
        expect(call.$3[#existingWorkPolicy], ExistingWorkPolicy.replace);
      },
    );

    test('automatic keeps the periodic work at start', () async {
      const automatic = BackupSchedule(mode: BackupMode.automatic);
      await scheduler.apply(automatic, texts);
      workmanager.calls.clear();
      await scheduler.apply(automatic, texts, atStartup: true);
      final call = workmanager.calls.firstWhere(
        (c) => c.$1 == 'registerPeriodicTask',
      );
      expect(call.$3[#existingWorkPolicy], ExistingPeriodicWorkPolicy.keep);
    });
  });

  // The scheduler is built with isIOS: false, so these run the Android branch on any host.
  const isIOS = false;

  test('manual cancels every task and the reminder', () async {
    await scheduler.apply(const BackupSchedule(mode: BackupMode.manual), texts);
    expect(
      workmanager.names.where((n) => n == 'cancelByUniqueName'),
      hasLength(3),
    );
    expect(workmanager.names, isNot(contains('registerPeriodicTask')));
    expect(cancelledReminders, 1);
  });

  test(
    'automatic is periodic with no network condition, as a foreground service',
    () async {
      await scheduler.apply(
        const BackupSchedule(mode: BackupMode.automatic),
        texts,
      );
      final call = workmanager.calls.firstWhere(
        (c) => c.$1 == 'registerPeriodicTask',
      );
      expect(call.$2.first, BackgroundTasks.automatic);
      // The laptop is on the local network, often a hotspot or a router with no internet;
      // Android never sees such a network as "unmetered with internet", so the run itself
      // looks for the laptop instead.
      final constraints = call.$3[#constraints] as Constraints;
      expect(constraints.networkType, NetworkType.notRequired);
      final foreground =
          call.$3[#foregroundServiceConfig] as ForegroundServiceConfig;
      expect(foreground.foregroundServiceType, ForegroundServiceType.dataSync);
      expect(call.$3[#frequency], const Duration(hours: 1));
    },
    skip: isIOS,
  );

  test(
    'scheduled is a one-off task delayed to the next Thursday 21:00',
    () async {
      final now = DateTime(2026, 11, 28, 12); // Saturday
      await scheduler.apply(
        const BackupSchedule(mode: BackupMode.scheduled),
        texts,
        now: now,
      );
      final call = workmanager.calls.firstWhere(
        (c) => c.$1 == 'registerOneOffTask',
      );
      expect(call.$2.first, BackgroundTasks.scheduledA);
      expect(call.$3[#initialDelay], DateTime(2026, 12, 3, 21).difference(now));
      expect(call.$3[#existingWorkPolicy], ExistingWorkPolicy.replace);
      final constraints = call.$3[#constraints] as Constraints;
      expect(constraints.networkType, NetworkType.notRequired);
    },
    skip: isIOS,
  );

  test(
    're-enqueuing from inside a scheduled run uses the other name',
    () async {
      await scheduler.apply(
        const BackupSchedule(mode: BackupMode.scheduled),
        texts,
        currentTask: BackgroundTasks.scheduledA,
        now: DateTime(2026, 12, 3, 21, 5),
      );
      final call = workmanager.calls.firstWhere(
        (c) => c.$1 == 'registerOneOffTask',
      );
      expect(call.$2.first, BackgroundTasks.scheduledB);
      // The running task is never cancelled.
      expect(
        workmanager.calls.where(
          (c) =>
              c.$1 == 'cancelByUniqueName' &&
              c.$2.first == BackgroundTasks.scheduledA,
        ),
        isEmpty,
      );
    },
    skip: isIOS,
  );
}
