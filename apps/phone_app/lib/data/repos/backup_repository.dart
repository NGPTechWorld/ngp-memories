import 'dart:async';

import 'package:memories_core/memories_core.dart';

import '/core/services/gallery/gallery_service.dart';
import '/core/services/notifications/run_notice_rules.dart';
import '/core/services/notifications/run_notifier.dart';
import '/data/entity/backup_status_entity.dart';
import '/data/enums/attempt_result.dart';
import '/data/enums/run_kind.dart';
import '/data/models/app_failure.dart';
import '/data/models/app_response.dart';
import '/data/repos/laptop_repository.dart';
import '/data/repos/library_repository.dart';
import '/data/repos/pairing_repository.dart';
import '/data/repos/status_repository.dart';

enum BackupStage { scanning, connecting, uploading, waitingForLaptop }

class BackupProgress {
  const BackupProgress({
    required this.stage,
    this.scanDone = 0,
    this.scanTotal = 0,
    this.filesDone = 0,
    this.filesTotal = 0,
    this.resumedAfterCut = false,
  });

  final BackupStage stage;
  final int scanDone;
  final int scanTotal;

  /// Files verified (or given up on) in this batch, out of [filesTotal] that needed sending.
  final int filesDone;
  final int filesTotal;

  /// The connection came back after a cut and the current file continues from the laptop's
  /// offset («رجع الاتصال. عم نكمّل…»).
  final bool resumedAfterCut;
}

class BackupRunSummary {
  const BackupRunSummary({
    required this.result,
    required this.coverage,
    required this.uploaded,
    required this.failed,
  });

  final AttemptResult result;
  final CoverageSnapshotEntity? coverage;
  final int uploaded;
  final int failed;
}

typedef UploadEngineFactory =
    UploadEngine Function(MemoriesClient client, MediaSource source);

/// One backup run (spec §6): scan → find the laptop → `PUT /inventory` → coverage → upload →
/// coverage again. The same code runs from the home screen and from background tasks.
abstract class BackupRepository {
  Stream<BackupProgress> get progress;

  bool get isRunning;

  /// Never throws. A run that ends early still records `lastAttemptAt` / `lastAttemptResult`.
  /// [kind] says who started it (saved in the run lock, so a reopened app can tell).
  Future<AppResponse<BackupRunSummary>> run({
    RunKind kind = RunKind.manualBackup,
  });

  void cancel();

  /// Stops the run because the OS ended its time (recorded as [AttemptResult.interrupted]).
  void interrupt();
}

class ImpBackupRepository implements BackupRepository {
  ImpBackupRepository({
    required this._library,
    required this._laptop,
    required this._status,
    UploadEngineFactory? engineFactory,
    DateTime Function()? clock,
    this._calculator = const CoverageCalculator(),
    this._notifier,
    this.stopCheckInterval = const Duration(seconds: 2),
  }) : _engineFactory = engineFactory ?? _defaultEngine,
       _clock = clock ?? DateTime.now;

  /// How often a run looks for a stop asked from another isolate (the app stopping a
  /// background run).
  final Duration stopCheckInterval;
  final RunNotifier? _notifier;

  final LibraryRepository _library;
  final LaptopRepository _laptop;
  final StatusRepository _status;
  final UploadEngineFactory _engineFactory;
  final DateTime Function() _clock;
  final CoverageCalculator _calculator;
  final StreamController<BackupProgress> _progress =
      StreamController.broadcast();

  bool _running = false;
  bool _cancelled = false;
  UploadEngine? _engine;

  static UploadEngine _defaultEngine(
    MemoriesClient client,
    MediaSource source,
  ) => UploadEngine(client: client, source: source);

  @override
  Stream<BackupProgress> get progress => _progress.stream;

  @override
  bool get isRunning => _running;

  @override
  void cancel() {
    _cancelled = true;
    _engine?.cancel();
  }

  bool _interrupted = false;

  @override
  void interrupt() {
    _interrupted = true;
    cancel();
  }

  @override
  Future<AppResponse<BackupRunSummary>> run({
    RunKind kind = RunKind.manualBackup,
  }) async {
    if (_running) {
      return const AppResponse.fail(AppFailure(FailureKind.alreadyRunning));
    }
    final lock = await _status.acquireLock(kind: kind);
    if (lock == null) {
      return const AppResponse.fail(AppFailure(FailureKind.alreadyRunning));
    }
    _running = true;
    _lock = lock;
    _kind = kind;
    _filesDone = 0;
    _filesTotal = 0;
    _cancelled = false;
    final stopWatch = Timer.periodic(stopCheckInterval, (_) async {
      if (!_cancelled && await lock.stopRequested()) cancel();
    });
    _interrupted = false;
    _wasWaiting = false;
    _resumed = false;
    _currentSha = null;
    LaptopConnection? connection;
    try {
      var outcome = await _run((opened) => connection = opened);
      if (_interrupted && outcome.result == AttemptResult.cancelled) {
        outcome = _Outcome.failed(const AppFailure(FailureKind.interrupted));
      }
      await _status.recordAttempt(
        LastAttemptEntity(at: _clock().toUtc(), result: outcome.result),
      );
      await _notifyEnd(outcome);
      return outcome.response;
    } finally {
      stopWatch.cancel();
      connection?.client.close();
      _engine = null;
      _lock = null;
      _running = false;
      await lock.release();
    }
  }

  Future<_Outcome> _run(void Function(LaptopConnection) onConnected) async {
    // Anything created or modified after this moment is not covered by this run's snapshot.
    final scanStartedAt = _clock().toUtc();
    _emit(const BackupProgress(stage: BackupStage.scanning));
    final scan = await _library.scan(
      isCancelled: () => _cancelled,
      onProgress: (done, total) => _emit(
        BackupProgress(
          stage: BackupStage.scanning,
          scanDone: done,
          scanTotal: total,
        ),
      ),
    );
    if (!scan.success) return _Outcome.failed(scan.failure!);
    if (_cancelled) {
      return _Outcome.failed(const AppFailure(FailureKind.cancelled));
    }
    final library = scan.data!;

    _emit(const BackupProgress(stage: BackupStage.connecting));
    final connected = await _laptop.connect();
    if (!connected.success) return _Outcome.failed(connected.failure!);
    final connection = connected.data!;
    onConnected(connection);
    if (_cancelled) {
      return _Outcome.failed(const AppFailure(FailureKind.cancelled));
    }

    final Map<String, BlobState> states;
    try {
      final inventory = await connection.client.putInventory(
        library.items,
        permissionLimited: library.access != GalleryAccess.full,
      );
      states = inventory.states;
    } on MemoriesException catch (error) {
      return _Outcome.failed(failureFor(error));
    }
    final verified = {
      for (final entry in states.entries)
        if (entry.value == BlobState.verified) entry.key,
    };
    await _saveCoverage(library, verified, connection, scanStartedAt);

    final engine = _engineFactory(
      connection.client,
      _library.createMediaSource(),
    );
    _engine = engine;
    if (_cancelled) engine.cancel();
    final subscription = engine.progress.listen(_forwardUpload);
    final UploadRunResult result;
    try {
      result = await engine.run(items: library.items, states: states);
    } finally {
      await subscription.cancel();
      await engine.dispose();
    }

    final coverage = await _saveCoverage(
      library,
      {...verified, ...result.verifiedSha256},
      connection,
      scanStartedAt,
    );
    // The coverage above is saved whatever the outcome: files verified before a cut stay verified.
    _Outcome summary(AttemptResult result, AppFailure failure) =>
        _Outcome(result, AppResponse.fail(failure));
    return switch (result.outcome) {
      UploadOutcome.completed => _Outcome(
        AttemptResult.completed,
        AppResponse.ok(
          BackupRunSummary(
            result: AttemptResult.completed,
            coverage: coverage,
            uploaded: result.verifiedSha256.length,
            failed: result.failedSha256.length,
          ),
        ),
      ),
      UploadOutcome.laptopUnreachable => summary(
        AttemptResult.laptopNotFound,
        const AppFailure(FailureKind.laptopNotFound),
      ),
      UploadOutcome.unauthorized => summary(
        AttemptResult.needsPairing,
        const AppFailure(FailureKind.notPaired),
      ),
      UploadOutcome.certificateMismatch => summary(
        AttemptResult.needsPairing,
        const AppFailure(FailureKind.notYourLaptop),
      ),
      UploadOutcome.diskFull => summary(
        AttemptResult.laptopDiskFull,
        const AppFailure(FailureKind.laptopDiskFull),
      ),
      UploadOutcome.cancelled => summary(
        AttemptResult.cancelled,
        const AppFailure(FailureKind.cancelled),
      ),
      UploadOutcome.protocolError => summary(
        AttemptResult.failed,
        const AppFailure(FailureKind.protocolError),
      ),
    };
  }

  Future<CoverageSnapshotEntity> _saveCoverage(
    ScannedLibrary library,
    Set<String> verified,
    LaptopConnection connection,
    DateTime scanStartedAt,
  ) async {
    final snapshot = CoverageSnapshotEntity.fromCoverage(
      _calculator.compute(items: library.items, verifiedSha256: verified),
      limitedAccess: library.access != GalleryAccess.full,
      computedAt: scanStartedAt,
      deviceId: connection.pairing.deviceId,
      certSha256: connection.pairing.certSha256,
      unreadablePhotos: library.unreadablePhotos,
      unreadableVideos: library.unreadableVideos,
      albumFilterActive: library.albumFilterActive,
    );
    await _status.saveCoverage(snapshot);
    return snapshot;
  }

  RunLock? _lock;
  bool _wasWaiting = false;
  bool _resumed = false;
  String? _currentSha;
  RunKind _kind = RunKind.manualBackup;
  int _filesDone = 0;
  int _filesTotal = 0;

  bool get _inApp => _kind == RunKind.manualBackup;

  /// «اكتمل النسخ» / «توقّف النسخ» ([noticeFor] decides whether to post anything).
  Future<void> _notifyEnd(_Outcome outcome) async {
    final notifier = _notifier;
    if (notifier == null) return;
    final response = outcome.response;
    final end = response.success
        ? RunEnd.completed
        : response.failure!.kind == FailureKind.cancelled
        ? RunEnd.stoppedByUser
        : RunEnd.stopped;
    await notifier.ended(
      RunActivity.backup,
      inApp: _inApp,
      end: end,
      done: _filesDone,
      total: _filesTotal,
      saved: response.data?.uploaded ?? 0,
    );
  }

  void _forwardUpload(UploadProgress event) {
    if (event.currentSha256 != _currentSha) {
      _currentSha = event.currentSha256;
      _resumed = false;
    }
    _filesDone = event.filesDone;
    _filesTotal = event.filesTotal;
    _notifier?.progress(
      RunActivity.backup,
      inApp: _inApp,
      done: event.filesDone,
      total: event.filesTotal,
    );
    final waiting = event.phase == UploadPhase.waitingForLaptop;
    if (_wasWaiting && event.phase == UploadPhase.uploading) _resumed = true;
    _wasWaiting = waiting;
    unawaited(_lock?.reportProgress(event.filesDone, event.filesTotal));
    _emit(
      BackupProgress(
        stage: waiting ? BackupStage.waitingForLaptop : BackupStage.uploading,
        filesDone: event.filesDone,
        filesTotal: event.filesTotal,
        resumedAfterCut: _resumed && !waiting,
      ),
    );
  }

  void _emit(BackupProgress progress) {
    if (!_progress.isClosed) _progress.add(progress);
  }
}

class _Outcome {
  const _Outcome(this.result, this.response);

  factory _Outcome.failed(AppFailure failure) =>
      _Outcome(attemptResultFor(failure), AppResponse.fail(failure));

  final AttemptResult result;
  final AppResponse<BackupRunSummary> response;
}

AttemptResult attemptResultFor(AppFailure failure) => switch (failure.kind) {
  FailureKind.laptopNotFound => AttemptResult.laptopNotFound,
  FailureKind.notYourLaptop ||
  FailureKind.notPaired => AttemptResult.needsPairing,
  FailureKind.laptopDiskFull => AttemptResult.laptopDiskFull,
  FailureKind.galleryDenied => AttemptResult.galleryDenied,
  FailureKind.cancelled => AttemptResult.cancelled,
  FailureKind.interrupted => AttemptResult.interrupted,
  _ => AttemptResult.failed,
};
