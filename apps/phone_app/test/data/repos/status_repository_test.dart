import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:memories_core/memories_core.dart';
import 'package:phone_app/data/entity/backup_status_entity.dart';
import 'package:phone_app/data/enums/attempt_result.dart';
import 'package:phone_app/data/enums/run_kind.dart';
import 'package:phone_app/data/repos/status_repository.dart';

void main() {
  late Directory dir;
  late ImpStatusRepository repo;

  setUp(() async {
    dir = await Directory.systemTemp.createTemp('status');
    repo = ImpStatusRepository(() async => dir);
  });
  tearDown(() => dir.delete(recursive: true));

  test('empty status before any attempt', () async {
    final status = (await repo.read()).data!;
    expect(status.lastAttempt, isNull);
    expect(status.coverage, isNull);
  });

  test('records the last attempt and the last success in UTC', () async {
    final ok = DateTime.utc(2026, 11, 26, 19);
    await repo.recordAttempt(
      LastAttemptEntity(at: ok, result: AttemptResult.completed),
    );
    final failed = DateTime.utc(2026, 11, 27, 19);
    await repo.recordAttempt(
      LastAttemptEntity(at: failed, result: AttemptResult.laptopNotFound),
    );

    // A second repository reads from disk, like the UI after a background run.
    final status = (await ImpStatusRepository(() async => dir).read()).data!;
    expect(status.lastAttempt!.at, failed);
    expect(status.lastAttempt!.result, AttemptResult.laptopNotFound);
    expect(status.lastSuccessAt, ok);
  });

  test('coverage snapshot keeps the local calendar day', () async {
    final snapshot = CoverageSnapshotEntity.fromCoverage(
      CoveredThrough(
        day: DateTime(2026, 11, 26),
        remainingPhotos: 17,
        remainingVideos: 2,
      ),
      limitedAccess: true,
      computedAt: DateTime.utc(2026, 11, 28),
      deviceId: 'dev',
      certSha256: 'cert',
      unreadablePhotos: 2,
      unreadableVideos: 1,
    );
    await repo.saveCoverage(snapshot);
    final read = (await repo.read()).data!.coverage!;
    expect(read.kind, CoverageKind.coveredThrough);
    expect(read.day, DateTime(2026, 11, 26));
    expect(read.remainingPhotos, 17);
    expect(read.remainingVideos, 2);
    expect(read.limitedAccess, isTrue);
    expect(read.belongsTo('dev', 'cert'), isTrue);
    expect(read.belongsTo('dev', 'other'), isFalse);
    expect(read.unreadablePhotos, 2);
    expect(read.unreadable, 3);
  });

  test('clear forgets coverage and attempts', () async {
    await repo.recordAttempt(
      LastAttemptEntity(
        at: DateTime.utc(2026, 11, 28),
        result: AttemptResult.completed,
      ),
    );
    await repo.clear();
    final status = (await repo.read()).data!;
    expect(status.lastAttempt, isNull);
    expect(status.lastSuccessAt, isNull);
    expect(status.coverage, isNull);
  });

  test('a corrupt status file reads as empty', () async {
    await File('${dir.path}/status.json').writeAsString('{not json');
    final result = await repo.read();
    expect(result.success, isTrue);
    expect(result.data!.lastAttempt, isNull);
  });

  group('run lock', () {
    late DateTime now;
    ImpStatusRepository at() => ImpStatusRepository(
      () async => dir,
      clock: () => now,
      heartbeatInterval: const Duration(hours: 1),
      settle: () async {},
    );

    setUp(() => now = DateTime.utc(2026, 11, 28, 12));

    test('exclusive until released', () async {
      final first = await at().acquireLock();
      expect(first, isNotNull);
      expect(await at().acquireLock(), isNull);
      await first!.release();
      expect(await at().acquireLock(), isNotNull);
    });

    test('the lock file is always a whole {owner, heartbeat}', () async {
      final lock = (await at().acquireLock())!;
      final text = await File('${dir.path}/run.lock').readAsString();
      expect(text, contains(lock.owner));
      expect(text, contains('heartbeat'));
      expect(dir.listSync().where((e) => e.path.endsWith('.tmp')), isEmpty);
    });

    test('an empty or foreign file is not a lock', () async {
      await File('${dir.path}/run.lock').writeAsString('');
      expect(await at().acquireLock(), isNotNull);
    });

    test('a long run that keeps beating is not stolen', () async {
      final lock = (await at().acquireLock())!;
      for (var i = 0; i < 10; i++) {
        now = now.add(const Duration(minutes: 2));
        await lock.heartbeat();
        expect(await at().acquireLock(), isNull, reason: 'minute ${2 * i}');
      }
    });

    test('a killed run stops beating and its lock goes stale', () async {
      final killed = (await at().acquireLock())!;
      now = now.add(const Duration(minutes: 2));
      expect(await at().acquireLock(), isNull);
      now = now.add(const Duration(minutes: 2));
      final next = await at().acquireLock();
      expect(next, isNotNull);
      // The killed run waking up later must not remove the new owner's lock.
      await killed.heartbeat();
      await killed.release();
      expect(await at().acquireLock(), isNull);
    });
  });

  group('who holds the lock', () {
    late DateTime now;
    ImpStatusRepository process(int id, {bool ui = false}) =>
        ImpStatusRepository(
          () async => dir,
          clock: () => now,
          heartbeatInterval: const Duration(hours: 1),
          progressInterval: Duration.zero,
          settle: () async {},
          processId: () => id,
        )..isUiIsolate = ui;

    setUp(() => now = DateTime.utc(2026, 11, 29, 12));

    test('a lock from another process is dead at once', () async {
      // The app was swiped away mid-backup and opened again: a new process.
      final killed = (await process(
        100,
      ).acquireLock(kind: RunKind.manualBackup))!;
      await killed.reportProgress(600, 1200);

      final reopened = process(200, ui: true);
      expect(await reopened.currentRun(), isNull);
      final interrupted = (await reopened.read()).data!.interruptedRun!;
      expect(interrupted.kind, RunKind.manualBackup);
      expect(interrupted.filesDone, 600);
      expect(interrupted.filesTotal, 1200);
      expect(await reopened.acquireLock(), isNotNull);
    });

    test('a background run in the same process stays held', () async {
      final worker = (await process(
        100,
      ).acquireLock(kind: RunKind.automaticBackup))!;
      await worker.reportProgress(3, 10);

      final ui = process(100, ui: true);
      final held = (await ui.currentRun())!;
      expect(held.kind, RunKind.automaticBackup);
      expect(held.filesDone, 3);
      expect(held.filesTotal, 10);
      expect(await ui.acquireLock(), isNull);
      expect((await ui.read()).data!.interruptedRun, isNull);
    });

    test('a UI run the new UI did not start died with the old UI', () async {
      // Same process, but the Flutter engine of the screen was recreated.
      await process(100, ui: true).acquireLock(kind: RunKind.manualBackup);
      final newUi = process(100, ui: true);
      expect(await newUi.currentRun(), isNull);
      expect((await newUi.read()).data!.interruptedRun, isNotNull);
    });

    test('a background isolate never steals a live UI run', () async {
      await process(100, ui: true).acquireLock(kind: RunKind.manualBackup);
      expect(
        await process(100).acquireLock(kind: RunKind.scheduledBackup),
        isNull,
      );
    });

    test(
      'a lock written before pids were saved uses the heartbeat only',
      () async {
        await File('${dir.path}/run.lock').writeAsString(
          '{"owner":"old","heartbeat":"${now.toIso8601String()}"}',
        );
        final reader = process(200, ui: true);
        final held = (await reader.currentRun())!;
        expect(held.kind, isNull);
        now = now.add(const Duration(minutes: 4));
        expect(await reader.currentRun(), isNull);
        // Unknown kind: nothing to offer to continue.
        expect((await reader.read()).data!.interruptedRun, isNull);
      },
    );

    test('a restore cut off is not offered as a backup to continue', () async {
      await process(100).acquireLock(kind: RunKind.restore);
      final reopened = process(200, ui: true);
      expect(await reopened.currentRun(), isNull);
      expect((await reopened.read()).data!.interruptedRun, isNull);
    });

    test('starting a backup continues it; a completed one clears it', () async {
      await process(100).acquireLock(kind: RunKind.manualBackup);
      final reopened = process(200, ui: true);
      await reopened.currentRun();
      expect((await reopened.read()).data!.interruptedRun, isNotNull);

      final again = (await reopened.acquireLock(kind: RunKind.manualBackup))!;
      expect((await reopened.read()).data!.interruptedRun, isNull);
      await again.release();

      // Cut off again, then completed by another run.
      await process(300).acquireLock(kind: RunKind.manualBackup);
      await reopened.currentRun();
      expect((await reopened.read()).data!.interruptedRun, isNotNull);
      await reopened.recordAttempt(
        LastAttemptEntity(at: now, result: AttemptResult.completed),
      );
      expect((await reopened.read()).data!.interruptedRun, isNull);
    });

    test('the user can dismiss it', () async {
      await process(100).acquireLock(kind: RunKind.manualBackup);
      final reopened = process(200, ui: true);
      await reopened.currentRun();
      await reopened.dismissInterruptedRun();
      expect((await reopened.read()).data!.interruptedRun, isNull);
    });

    test('progress keeps the lock whole and fresh', () async {
      final lock = (await process(
        100,
      ).acquireLock(kind: RunKind.manualBackup))!;
      now = now.add(const Duration(minutes: 2));
      await lock.reportProgress(5, 9);
      now = now.add(const Duration(minutes: 2));
      // Four minutes after it started, but the progress write was a heartbeat.
      final held = (await process(100).currentRun())!;
      expect(held.filesDone, 5);
      expect(held.kind, RunKind.manualBackup);
    });
  });

  group('stop request across isolates', () {
    // Two repositories on the same folder stand for the UI isolate and a background isolate.
    test('the running side sees a stop asked by the other side', () async {
      final background = ImpStatusRepository(() async => dir);
      final lock = (await background.acquireLock(
        kind: RunKind.automaticBackup,
      ))!;
      expect(await lock.stopRequested(), isFalse);

      expect(await ImpStatusRepository(() async => dir).requestStop(), isTrue);

      expect(await lock.stopRequested(), isTrue);
      await lock.release();
    });

    test('nothing running: no request is left behind', () async {
      expect(await repo.requestStop(), isFalse);
      final lock = (await repo.acquireLock())!;
      expect(await lock.stopRequested(), isFalse);
      await lock.release();
    });

    test('a request for an earlier run never stops the next one', () async {
      final first = (await repo.acquireLock())!;
      await ImpStatusRepository(() async => dir).requestStop();
      await first.release();

      final next = (await repo.acquireLock())!;
      expect(await next.stopRequested(), isFalse);
      await next.release();
    });
  });
}
