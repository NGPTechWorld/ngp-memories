import 'dart:async';
import 'dart:math';

import '../client/exceptions.dart';
import '../client/memories_client.dart';
import '../model/blob_state.dart';
import '../model/media_item.dart';
import '../protocol/constants.dart';
import 'media_source.dart';

enum UploadPhase { uploading, waitingForLaptop, finished }

class UploadProgress {
  const UploadProgress({
    required this.phase,
    required this.filesDone,
    required this.filesTotal,
    this.currentSha256,
    this.currentSentBytes = 0,
    this.currentTotalBytes = 0,
  });

  final UploadPhase phase;
  final String? currentSha256;
  final int currentSentBytes;
  final int currentTotalBytes;
  final int filesDone;
  final int filesTotal;
}

enum UploadOutcome {
  completed,
  laptopUnreachable,
  unauthorized,
  certificateMismatch,
  diskFull,
  cancelled,

  /// The laptop rejected a request the phone should never send: a bug, not a network problem.
  protocolError,
}

class UploadRunResult {
  const UploadRunResult({
    required this.outcome,
    required this.verifiedSha256,
    required this.failedSha256,
  });

  final UploadOutcome outcome;
  final Set<String> verifiedSha256;
  final Set<String> failedSha256;
}

class _Stop implements Exception {
  const _Stop(this.outcome);

  final UploadOutcome outcome;
}

/// Sends every non-verified blob, oldest first, resuming from the laptop's offset after any cut.
class UploadEngine {
  UploadEngine({
    required this._client,
    required this._source,
    this.chunkSize = kChunkSize,
    this.retryDelays = const [
      Duration(seconds: 1),
      Duration(seconds: 2),
      Duration(seconds: 4),
      Duration(seconds: 8),
      Duration(seconds: 16),
      Duration(seconds: 30),
    ],
    this.maxCorruptRetries = 3,
    Future<void> Function(Duration)? sleep,
  }) : _sleep = sleep ?? ((delay) => Future<void>.delayed(delay));

  final MemoriesClient _client;
  final MediaSource _source;
  final int chunkSize;
  final List<Duration> retryDelays;
  final int maxCorruptRetries;
  final Future<void> Function(Duration) _sleep;
  final StreamController<UploadProgress> _progress =
      StreamController.broadcast();

  bool _running = false;
  bool _cancelled = false;

  /// Completes on [cancel] so a back-off sleep ends at once; replaced at the start of every run.
  Completer<void> _cancelSignal = Completer<void>();
  int _failuresInARow = 0;
  int _filesDone = 0;
  int _filesTotal = 0;

  Stream<UploadProgress> get progress => _progress.stream;

  void cancel() {
    _cancelled = true;
    if (!_cancelSignal.isCompleted) _cancelSignal.complete();
  }

  /// Closes the progress stream. Call when the engine is no longer needed.
  Future<void> dispose() => _progress.close();

  Future<UploadRunResult> run({
    required List<MediaItem> items,
    required Map<String, BlobState> states,
  }) async {
    if (_running) {
      throw StateError('UploadEngine.run() is already in progress.');
    }
    _running = true;
    _cancelled = false;
    _cancelSignal = Completer<void>();
    _failuresInARow = 0;
    _filesDone = 0;
    final seen = <String>{};
    final work =
        items
            .where(
              (item) =>
                  states[item.sha256] != BlobState.verified &&
                  seen.add(item.sha256),
            )
            .toList()
          ..sort((a, b) => a.takenAt.compareTo(b.takenAt));
    _filesTotal = work.length;
    final verified = <String>{};
    final failed = <String>{};
    var outcome = UploadOutcome.completed;
    try {
      for (final item in work) {
        try {
          if (await _uploadOne(item)) {
            verified.add(item.sha256);
          } else {
            failed.add(item.sha256);
          }
        } on _Stop {
          rethrow;
        } on Exception {
          // One unreadable gallery item (deleted file, bad id) must not abort the whole run.
          failed.add(item.sha256);
        }
        _filesDone++;
      }
    } on _Stop catch (stop) {
      outcome = stop.outcome;
    } finally {
      _running = false;
      _emit(UploadPhase.finished);
    }
    // Broadcast events are delivered asynchronously; let listeners see `finished` before run() completes.
    await Future<void>.delayed(Duration.zero);
    return UploadRunResult(
      outcome: outcome,
      verifiedSha256: verified,
      failedSha256: failed,
    );
  }

  /// True when verified, false when it stayed corrupt after [maxCorruptRetries] attempts.
  Future<bool> _uploadOne(MediaItem item) async {
    var corruptCount = 0;
    var offset = await _offsetFor(item);
    if (offset == null) {
      return true;
    }
    while (true) {
      _checkCancelled();
      if (offset! >= item.size && item.size > 0) {
        // Everything is there but not verified yet (e.g. cut after the last byte): re-ask.
        offset = await _offsetFor(item);
        if (offset == null) {
          return true;
        }
      }
      if (offset > item.size) {
        return false;
      }
      final length = min(chunkSize, item.size - offset);
      try {
        final bytes = await _source.readChunk(item, offset, length);
        if (bytes.length != length) {
          // The file changed after hashing: sending a short chunk would never converge.
          return false;
        }
        _checkCancelled();
        final status = await _client.uploadChunk(
          sha256: item.sha256,
          offset: offset,
          totalLength: item.size,
          bytes: bytes,
        );
        _failuresInARow = 0;
        switch (status.state) {
          case BlobState.verified:
            _emit(UploadPhase.uploading, item: item, sent: item.size);
            return true;
          case BlobState.corrupt:
            corruptCount++;
            if (corruptCount >= maxCorruptRetries) {
              return false;
            }
            offset = 0;
          case BlobState.receiving || BlobState.missing:
            offset = status.receivedBytes;
            _emit(UploadPhase.uploading, item: item, sent: offset);
        }
      } on OffsetMismatchException catch (mismatch) {
        offset = mismatch.receivedBytes;
      } on MemoriesException catch (error) {
        if (!_isTransient(error)) {
          throw _Stop(_outcomeFor(error));
        }
        await _waitBeforeRetry(item);
        offset = await _offsetFor(item);
        if (offset == null) {
          return true;
        }
      }
    }
  }

  /// The offset to continue from, or null when the blob is already verified.
  Future<int?> _offsetFor(MediaItem item) async {
    while (true) {
      _checkCancelled();
      try {
        // Only an accepted chunk resets the retry counter (see _uploadOne): a laptop that answers
        // status but drops every upload must still end as laptopUnreachable.
        final status = await _client.blobStatus(item.sha256);
        return switch (status.state) {
          BlobState.verified => null,
          BlobState.receiving => status.receivedBytes,
          BlobState.missing || BlobState.corrupt => 0,
        };
      } on MemoriesException catch (error) {
        if (!_isTransient(error)) {
          throw _Stop(_outcomeFor(error));
        }
        await _waitBeforeRetry(item);
      }
    }
  }

  Future<void> _waitBeforeRetry(MediaItem item) async {
    if (_failuresInARow >= retryDelays.length) {
      throw const _Stop(UploadOutcome.laptopUnreachable);
    }
    _emit(UploadPhase.waitingForLaptop, item: item);
    await Future.any([
      _sleep(retryDelays[_failuresInARow]),
      _cancelSignal.future,
    ]);
    _checkCancelled();
    _failuresInARow++;
  }

  void _checkCancelled() {
    if (_cancelled) {
      throw const _Stop(UploadOutcome.cancelled);
    }
  }

  /// Worth backing off and re-asking the offset: network loss, or a server-side cut that kept the partial.
  bool _isTransient(MemoriesException error) => switch (error) {
    LaptopUnreachableException() => true,
    MemoriesApiException(code: 'body_interrupted' || 'index_write_failed') =>
      true,
    _ => false,
  };

  UploadOutcome _outcomeFor(MemoriesException error) => switch (error) {
    UnauthorizedException() => UploadOutcome.unauthorized,
    CertificateMismatchException() => UploadOutcome.certificateMismatch,
    MemoriesApiException(code: 'disk_full') => UploadOutcome.diskFull,
    LaptopUnreachableException() => UploadOutcome.laptopUnreachable,
    _ => UploadOutcome.protocolError,
  };

  void _emit(UploadPhase phase, {MediaItem? item, int sent = 0}) {
    if (_progress.isClosed) return;
    _progress.add(
      UploadProgress(
        phase: phase,
        currentSha256: item?.sha256,
        currentSentBytes: sent,
        currentTotalBytes: item?.size ?? 0,
        filesDone: _filesDone,
        filesTotal: _filesTotal,
      ),
    );
  }
}
