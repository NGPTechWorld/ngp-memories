import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:math';

import 'package:flutter/foundation.dart';
import 'package:path/path.dart' as p;

import '/data/entity/backup_status_entity.dart';
import '/data/enums/attempt_result.dart';
import '/data/enums/run_kind.dart';
import '/data/models/app_failure.dart';
import '/data/models/app_response.dart';

/// Last attempt, last coverage and the run lock. Stored as small files in the app support folder
/// (not `GetStorage`), because the background isolate writes them and the UI isolate must read
/// what it wrote: each read goes to disk.
abstract class StatusRepository {
  Future<AppResponse<BackupStatusEntity>> read();

  Future<AppResponse<void>> recordAttempt(LastAttemptEntity attempt);

  Future<AppResponse<void>> saveCoverage(CoverageSnapshotEntity coverage);

  /// Forgets coverage, last attempt and last success: they belonged to the previous pairing.
  Future<AppResponse<void>> clear();

  /// The run lock, or null while another live run (UI or background isolate) holds it.
  ///
  /// A lock is dead when it was written by another process (the app was closed or killed and
  /// opened again), when a UI-only run is found by a UI that did not start it, or when its
  /// heartbeat is older than the stale limit. A dead backup is remembered as interrupted, unless
  /// this call starts a backup, which continues it.
  Future<RunLock?> acquireLock({RunKind kind = RunKind.manualBackup});

  /// The live run holding the lock, if any. Sweeps a dead lock (and records it as interrupted)
  /// so a reopened app can offer to continue.
  Future<HeldRunEntity?> currentRun();

  /// «بعدين» on the interrupted-backup card.
  Future<AppResponse<void>> dismissInterruptedRun();

  /// Asks the run holding the lock to stop, whichever isolate it runs in (the app stopping an
  /// automatic or scheduled backup). The run sees it through [RunLock.stopRequested]. False when
  /// nothing is running.
  Future<bool> requestStop();
}

class ImpStatusRepository implements StatusRepository {
  ImpStatusRepository(
    this._directory, {
    DateTime Function()? clock,
    this.heartbeatInterval = const Duration(seconds: 30),
    this.staleLockAfter = const Duration(minutes: 3),
    this.progressInterval = const Duration(seconds: 3),
    Future<void> Function()? settle,
    int Function()? processId,
  }) : _clock = clock ?? DateTime.now,
       _processId = processId ?? (() => pid),
       _settle =
           settle ??
           (() => Future<void>.delayed(const Duration(milliseconds: 50)));

  final Future<Directory> Function() _directory;
  final DateTime Function() _clock;
  final Duration heartbeatInterval;

  /// A lock whose heartbeat is older than this is from a run that was killed.
  final Duration staleLockAfter;
  final Future<void> Function() _settle;

  /// Progress is written into the lock at most this often (each write is also a heartbeat).
  final Duration progressInterval;
  final int Function() _processId;

  /// Set by `AppBinding.init` in the UI isolate (the background isolate leaves it false).
  bool isUiIsolate = false;

  /// Locks this isolate took: a UI isolate that finds a UI-only lock it does not own knows the
  /// previous UI died.
  final Set<String> _ownedHere = {};

  Future<File> _file(String name) async {
    final dir = await _directory();
    await dir.create(recursive: true);
    return File(p.join(dir.path, name));
  }

  Future<Map<String, Object?>> _readStatus() async {
    final file = await _file('status.json');
    if (!await file.exists()) return {};
    try {
      final decoded = jsonDecode(await file.readAsString());
      return decoded is Map<String, Object?> ? decoded : {};
    } on FormatException {
      return {};
    }
  }

  /// Temp file + rename, so a reader never sees half a file.
  Future<void> _writeStatus(Map<String, Object?> status) async {
    final file = await _file('status.json');
    // One temp file per writer: the UI and a background isolate may write at the same time.
    final temp = File('${file.path}.${_processId()}.${_newOwner()}.tmp');
    await temp.writeAsString(jsonEncode(status), flush: true);
    await temp.rename(file.path);
  }

  @override
  Future<AppResponse<BackupStatusEntity>> read() async {
    try {
      final status = await _readStatus();
      final attempt = status['last_attempt'];
      final coverage = status['coverage'];
      final success = status['last_success_at'];
      final interrupted = status['interrupted_run'];
      return AppResponse.ok(
        BackupStatusEntity(
          lastAttempt: attempt is Map<String, Object?>
              ? LastAttemptEntity.fromMap(attempt)
              : null,
          lastSuccessAt: success is String
              ? DateTime.parse(success).toUtc()
              : null,
          coverage: coverage is Map<String, Object?>
              ? CoverageSnapshotEntity.fromMap(coverage)
              : null,
          interruptedRun: interrupted is Map<String, Object?>
              ? InterruptedRunEntity.fromMap(interrupted)
              : null,
        ),
      );
    } on Object catch (error) {
      return AppResponse.fail(AppFailure(FailureKind.unexpected, '$error'));
    }
  }

  @override
  Future<AppResponse<void>> recordAttempt(LastAttemptEntity attempt) =>
      _update((status) {
        status['last_attempt'] = attempt.toMap();
        if (attempt.result == AttemptResult.completed) {
          status['last_success_at'] = attempt.at.toUtc().toIso8601String();
          status.remove('interrupted_run');
        }
      });

  @override
  Future<AppResponse<void>> saveCoverage(CoverageSnapshotEntity coverage) =>
      _update((status) => status['coverage'] = coverage.toMap());

  @override
  Future<AppResponse<void>> clear() => _update((status) {
    status
      ..remove('coverage')
      ..remove('last_attempt')
      ..remove('last_success_at')
      ..remove('interrupted_run');
  });

  @override
  Future<AppResponse<void>> dismissInterruptedRun() =>
      _update((status) => status.remove('interrupted_run'));

  Future<AppResponse<void>> _update(
    void Function(Map<String, Object?> status) change,
  ) async {
    try {
      final status = await _readStatus();
      change(status);
      await _writeStatus(status);
      return const AppResponse.ok(null);
    } on Object catch (error) {
      debugPrint('StatusRepository: write failed: $error');
      return AppResponse.fail(AppFailure(FailureKind.unexpected, '$error'));
    }
  }

  @override
  Future<RunLock?> acquireLock({RunKind kind = RunKind.manualBackup}) async {
    try {
      final now = _clock().toUtc();
      final held = await _readLock();
      if (held != null) {
        if (!_isDead(held, now)) return null;
        if (!kind.isBackup) await _rememberInterrupted(held);
      }
      final record = _LockRecord(
        owner: _newOwner(),
        heartbeat: now,
        pid: _processId(),
        kind: kind,
      );
      await _writeLock(record);
      // Two runs that both passed the check above: the last rename wins. Give it a moment, then
      // only the run whose token is on disk goes ahead.
      await _settle();
      if ((await _readLock())?.owner != record.owner) return null;
      _ownedHere.add(record.owner);
      // A new backup continues whatever was cut off before.
      if (kind.isBackup) await dismissInterruptedRun();
      return _FileRunLock(this, record, heartbeatInterval);
    } on FileSystemException catch (error) {
      debugPrint('StatusRepository: lock failed: $error');
      return null;
    }
  }

  @override
  Future<HeldRunEntity?> currentRun() async {
    try {
      final held = await _readLock();
      if (held == null) return null;
      if (_isDead(held, _clock().toUtc())) {
        await _rememberInterrupted(held);
        await _removeLock(held.owner);
        return null;
      }
      return HeldRunEntity(
        kind: held.kind,
        filesDone: held.filesDone,
        filesTotal: held.filesTotal,
      );
    } on FileSystemException catch (error) {
      debugPrint('StatusRepository: lock read failed: $error');
      return null;
    }
  }

  bool _isDead(_LockRecord held, DateTime now) {
    // One process per app: WorkManager workers run in it as other isolates.
    if (held.pid != null && held.pid != _processId()) return true;
    final kind = held.kind;
    if (isUiIsolate &&
        kind != null &&
        kind.runsInUi &&
        !_ownedHere.contains(held.owner)) {
      return true;
    }
    return now.difference(held.heartbeat) >= staleLockAfter;
  }

  Future<void> _rememberInterrupted(_LockRecord held) async {
    final kind = held.kind;
    if (kind == null || !kind.isBackup) return;
    await _update(
      (status) => status['interrupted_run'] = InterruptedRunEntity(
        kind: kind,
        at: held.heartbeat,
        filesDone: held.filesDone,
        filesTotal: held.filesTotal,
      ).toMap(),
    );
  }

  static final Random _random = Random.secure();

  static String _newOwner() => List<int>.generate(
    16,
    (_) => _random.nextInt(256),
  ).map((b) => b.toRadixString(16).padLeft(2, '0')).join();

  Future<_LockRecord?> _readLock() async {
    final lock = await _file('run.lock');
    if (!await lock.exists()) return null;
    try {
      final map = jsonDecode(await lock.readAsString());
      if (map is! Map<String, Object?>) return null;
      final owner = map['owner'];
      final beat = DateTime.tryParse('${map['heartbeat']}');
      if (owner is! String || beat == null) return null;
      return _LockRecord(
        owner: owner,
        heartbeat: beat.toUtc(),
        pid: map['pid'] as int?,
        kind: RunKind.fromName(map['kind']),
        filesDone: map['files_done'] as int? ?? 0,
        filesTotal: map['files_total'] as int? ?? 0,
      );
    } on FormatException {
      // Not a lock we wrote (only whole files are ever renamed into place): treat as absent.
      return null;
    }
  }

  /// Temp file + rename: the lock file on disk is always a complete record.
  Future<void> _writeLock(_LockRecord record) async {
    final lock = await _file('run.lock');
    final temp = File('${lock.path}.${record.owner}.tmp');
    await temp.writeAsString(jsonEncode(record.toMap()), flush: true);
    await temp.rename(lock.path);
  }

  Future<void> _beat(_LockRecord record) async {
    try {
      if ((await _readLock())?.owner != record.owner) return;
      await _writeLock(record.copyWith(heartbeat: _clock().toUtc()));
    } on FileSystemException catch (error) {
      debugPrint('StatusRepository: heartbeat failed: $error');
    }
  }

  /// Holds the owner of the run asked to stop: a request names one run, so a late request can
  /// never stop the next run.
  static const String _stopFile = 'stop.request';

  @override
  Future<bool> requestStop() async {
    try {
      final held = await _readLock();
      if (held == null) return false;
      final file = await _file(_stopFile);
      final temp = File('${file.path}.${_newOwner()}.tmp');
      await temp.writeAsString(held.owner, flush: true);
      await temp.rename(file.path);
      return true;
    } on FileSystemException catch (error) {
      debugPrint('StatusRepository: stop request failed: $error');
      return false;
    }
  }

  Future<bool> _isStopRequested(String owner) async {
    try {
      final file = await _file(_stopFile);
      if (!await file.exists()) return false;
      return (await file.readAsString()).trim() == owner;
    } on FileSystemException {
      return false;
    }
  }

  Future<void> _removeLock(String owner) async {
    try {
      final stop = await _file(_stopFile);
      if (await stop.exists()) await stop.delete();
      if ((await _readLock())?.owner != owner) return;
      final lock = await _file('run.lock');
      if (await lock.exists()) await lock.delete();
    } on FileSystemException catch (error) {
      debugPrint('StatusRepository: unlock failed: $error');
    }
  }
}

class _LockRecord {
  const _LockRecord({
    required this.owner,
    required this.heartbeat,
    this.pid,
    this.kind,
    this.filesDone = 0,
    this.filesTotal = 0,
  });

  final String owner;
  final DateTime heartbeat;

  /// Null in locks written by 1.0.0 before this field existed: those use the heartbeat only.
  final int? pid;
  final RunKind? kind;
  final int filesDone;
  final int filesTotal;

  _LockRecord copyWith({
    DateTime? heartbeat,
    int? filesDone,
    int? filesTotal,
  }) => _LockRecord(
    owner: owner,
    heartbeat: heartbeat ?? this.heartbeat,
    pid: pid,
    kind: kind,
    filesDone: filesDone ?? this.filesDone,
    filesTotal: filesTotal ?? this.filesTotal,
  );

  Map<String, Object?> toMap() => {
    'owner': owner,
    'heartbeat': heartbeat.toUtc().toIso8601String(),
    'pid': pid,
    'kind': kind?.name,
    'files_done': filesDone,
    'files_total': filesTotal,
  };
}

/// Held by one backup or restore run, across isolates. Refreshes its heartbeat while it runs.
abstract class RunLock {
  String get owner;

  /// Writes a fresh heartbeat (also done on a timer).
  Future<void> heartbeat();

  /// Saves how far the run got, so a run cut off by closing the app can say «X من Y». Written
  /// at most every few seconds, and always for the last file.
  Future<void> reportProgress(int filesDone, int filesTotal);

  /// True once another side asked this run to stop ([StatusRepository.requestStop]).
  Future<bool> stopRequested();

  /// Removes the lock only if this run still owns it.
  Future<void> release();
}

class _FileRunLock implements RunLock {
  _FileRunLock(this._repo, this._record, Duration interval) {
    _timer = Timer.periodic(interval, (_) => heartbeat());
  }

  final ImpStatusRepository _repo;
  _LockRecord _record;
  late final Timer _timer;
  DateTime? _lastProgressWrite;

  /// Lock writes one after another: the timer's heartbeat and a progress write must not race on
  /// the same temp file.
  Future<void> _writes = Future<void>.value();

  @override
  String get owner => _record.owner;

  @override
  Future<void> heartbeat() =>
      _writes = _writes.then((_) => _repo._beat(_record));

  @override
  Future<void> reportProgress(int filesDone, int filesTotal) async {
    if (filesDone == _record.filesDone && filesTotal == _record.filesTotal) {
      return;
    }
    _record = _record.copyWith(filesDone: filesDone, filesTotal: filesTotal);
    final now = _repo._clock().toUtc();
    final last = _lastProgressWrite;
    final due =
        last == null ||
        now.difference(last) >= _repo.progressInterval ||
        filesDone >= filesTotal;
    if (!due) return;
    _lastProgressWrite = now;
    await heartbeat();
  }

  @override
  Future<bool> stopRequested() => _repo._isStopRequested(_record.owner);

  @override
  Future<void> release() async {
    _timer.cancel();
    await _writes;
    _repo._ownedHere.remove(_record.owner);
    await _repo._removeLock(_record.owner);
  }
}
