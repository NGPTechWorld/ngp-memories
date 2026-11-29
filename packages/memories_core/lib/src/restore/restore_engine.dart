import 'dart:async';
import 'dart:io';

import 'package:path/path.dart' as p;

import '../client/exceptions.dart';
import '../client/memories_client.dart';
import '../hashing/sha256_hex.dart';
import '../model/media_item.dart';
import '../util/disk_full.dart';

abstract interface class RestoreSink {
  /// True when this phone already has the file (nothing to download).
  Future<bool> has(String sha256);

  /// Stores [verifiedFile] (hash already checked) in the gallery and its albums.
  Future<void> save(File verifiedFile, MediaItem item);
}

enum RestoreOutcome {
  completed,
  laptopUnreachable,
  unauthorized,
  certificateMismatch,
  cancelled,

  /// This phone ran out of space while writing a download or saving it to the gallery.
  phoneStorageFull,

  /// The laptop answered in a way the phone never expects: a bug, not a network problem.
  protocolError,
}

class RestoreProgress {
  const RestoreProgress({
    required this.filesDone,
    required this.filesTotal,
    this.currentSha256,
    this.currentReceivedBytes = 0,
    this.currentTotalBytes = 0,
    this.isWaitingForLaptop = false,
  });

  final int filesDone;
  final int filesTotal;
  final String? currentSha256;
  final int currentReceivedBytes;
  final int currentTotalBytes;
  final bool isWaitingForLaptop;
}

class RestoreRunResult {
  const RestoreRunResult({
    required this.outcome,
    required this.restored,
    required this.failedSha256,
  });

  final RestoreOutcome outcome;
  final List<MediaItem> restored;
  final Set<String> failedSha256;
}

class _Stop implements Exception {
  const _Stop(this.outcome);

  final RestoreOutcome outcome;
}

/// Downloads verified blobs from the laptop, checks each hash, and hands it to the [RestoreSink].
class RestoreEngine {
  RestoreEngine({
    required this._client,
    required this._sink,
    required this._tempDir,
    this.retryDelays = const [
      Duration(seconds: 1),
      Duration(seconds: 2),
      Duration(seconds: 4),
      Duration(seconds: 8),
      Duration(seconds: 16),
      Duration(seconds: 30),
    ],
    Future<void> Function(Duration)? sleep,
  }) : _sleep = sleep ?? ((delay) => Future<void>.delayed(delay));

  static const int _maxHashFailures = 3;

  final MemoriesClient _client;
  final RestoreSink _sink;
  final Directory _tempDir;
  final List<Duration> retryDelays;
  final Future<void> Function(Duration) _sleep;
  final StreamController<RestoreProgress> _progress =
      StreamController.broadcast();

  bool _running = false;
  bool _cancelled = false;

  /// Completes on [cancel] so a back-off sleep ends at once; replaced at the start of every run.
  Completer<void> _cancelSignal = Completer<void>();
  int _failuresInARow = 0;
  int _filesDone = 0;
  int _filesTotal = 0;
  MediaItem? _current;

  Stream<RestoreProgress> get progress => _progress.stream;

  void cancel() {
    _cancelled = true;
    if (!_cancelSignal.isCompleted) _cancelSignal.complete();
  }

  /// Closes the progress stream. Call when the engine is no longer needed.
  Future<void> dispose() => _progress.close();

  Future<RestoreRunResult> run(List<MediaItem> items) async {
    if (_running) {
      throw StateError('RestoreEngine.run() is already in progress.');
    }
    _running = true;
    _cancelled = false;
    _cancelSignal = Completer<void>();
    _failuresInARow = 0;
    _filesDone = 0;
    _current = null;
    final restored = <MediaItem>[];
    final failed = <String>{};
    var outcome = RestoreOutcome.completed;
    try {
      await _tempDir.create(recursive: true);
      final work = _mergeDuplicates(items)
        ..sort((a, b) => a.takenAt.compareTo(b.takenAt));
      _filesTotal = work.length;
      for (final item in work) {
        _checkCancelled();
        _current = item;
        try {
          if (!await _sink.has(item.sha256)) {
            if (await _restoreOne(item)) {
              restored.add(item);
            } else {
              failed.add(item.sha256);
            }
          }
        } on _Stop {
          rethrow;
        } on FileSystemException catch (error) {
          // A full phone fails every item after this one too; keep the temp file to resume.
          if (isDiskFullError(error)) {
            throw const _Stop(RestoreOutcome.phoneStorageFull);
          }
          failed.add(item.sha256);
          await _deleteQuietly(_partFor(item));
        } on MemoriesApiException catch (error) {
          if (!_isPerBlob(error)) {
            throw const _Stop(RestoreOutcome.protocolError);
          }
          failed.add(item.sha256);
          await _deleteQuietly(_partFor(item));
        } on Exception {
          // One bad item (sink error, hash mismatch) must not abort the run.
          failed.add(item.sha256);
          await _deleteQuietly(_partFor(item));
        }
        _filesDone++;
      }
    } on _Stop catch (stop) {
      outcome = stop.outcome;
    } finally {
      _emit(_current, 0);
      _running = false;
    }
    // Broadcast events are delivered asynchronously; let listeners see the final one first.
    await Future<void>.delayed(Duration.zero);
    return RestoreRunResult(
      outcome: outcome,
      restored: restored,
      failedSha256: failed,
    );
  }

  /// One item per hash (the first seen), carrying the albums of every item with that hash, so a
  /// photo that sat in two albums (or on two phones) is restored once into all of them.
  static List<MediaItem> _mergeDuplicates(List<MediaItem> items) {
    final bySha = <String, MediaItem>{};
    for (final item in items) {
      final first = bySha[item.sha256];
      if (first == null) {
        bySha[item.sha256] = item;
        continue;
      }
      final albums = {...first.albums, ...item.albums}.toList();
      if (albums.length == first.albums.length) continue;
      bySha[item.sha256] = MediaItem(
        localId: first.localId,
        sha256: first.sha256,
        size: first.size,
        type: first.type,
        takenAt: first.takenAt,
        originalFilename: first.originalFilename,
        albums: albums,
      );
    }
    return bySha.values.toList();
  }

  /// Errors about one blob (gone from the laptop, a range it would not serve); anything else
  /// means the two sides disagree about the protocol.
  static bool _isPerBlob(MemoriesApiException error) =>
      error.code == 'not_found' ||
      error.code == 'bad_range' ||
      error.code == 'range_not_satisfiable';

  File _partFor(MediaItem item) =>
      File(p.join(_tempDir.path, '${item.sha256}.part'));

  Future<void> _deleteQuietly(File file) async {
    try {
      if (await file.exists()) await file.delete();
    } on Object {
      // Best effort: a stale temp file is replaced on the next run.
    }
  }

  /// True when restored, false when the hash stayed wrong after [_maxHashFailures] attempts.
  Future<bool> _restoreOne(MediaItem item) async {
    final part = _partFor(item);
    var hashFailures = 0;
    while (true) {
      _checkCancelled();
      var received = await part.exists() ? await part.length() : 0;
      if (received > item.size) {
        // Stale garbage: a range past the end would never converge.
        await part.delete();
        received = 0;
      }
      if (received < item.size) {
        try {
          final stream = await _client.downloadContent(
            item.sha256,
            fromByte: received,
          );
          final out = part.openWrite(mode: FileMode.append);
          try {
            await for (final chunk in stream) {
              out.add(chunk);
              if (chunk.isNotEmpty) {
                received += chunk.length;
                _failuresInARow = 0;
                _emit(item, received);
              }
              _checkCancelled();
            }
          } finally {
            await out.close();
          }
        } on LaptopUnreachableException {
          await _waitBeforeRetry(item);
          continue;
        } on UnauthorizedException {
          throw const _Stop(RestoreOutcome.unauthorized);
        } on CertificateMismatchException {
          throw const _Stop(RestoreOutcome.certificateMismatch);
        }
      }
      if (!await part.exists()) await part.create(); // zero-byte item
      if (await part.length() == item.size &&
          await sha256OfFile(part) == item.sha256) {
        await _sink.save(part, item);
        await part.delete();
        return true;
      }
      await part.delete();
      hashFailures++;
      if (hashFailures >= _maxHashFailures) return false;
    }
  }

  Future<void> _waitBeforeRetry(MediaItem item) async {
    if (_failuresInARow >= retryDelays.length) {
      throw const _Stop(RestoreOutcome.laptopUnreachable);
    }
    _emit(item, 0, waiting: true);
    await Future.any([
      _sleep(retryDelays[_failuresInARow]),
      _cancelSignal.future,
    ]);
    _checkCancelled();
    _failuresInARow++;
  }

  void _checkCancelled() {
    if (_cancelled) throw const _Stop(RestoreOutcome.cancelled);
  }

  void _emit(MediaItem? item, int received, {bool waiting = false}) {
    if (_progress.isClosed) return;
    _progress.add(
      RestoreProgress(
        filesDone: _filesDone,
        filesTotal: _filesTotal,
        currentSha256: item?.sha256,
        currentReceivedBytes: received,
        currentTotalBytes: item?.size ?? 0,
        isWaitingForLaptop: waiting,
      ),
    );
  }
}
