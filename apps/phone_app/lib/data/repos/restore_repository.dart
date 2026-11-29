import 'dart:async';
import 'dart:io';

import 'package:memories_core/memories_core.dart';

import '/core/services/gallery/gallery_service.dart';
import '/core/services/notifications/run_notice_rules.dart';
import '/core/services/notifications/run_notifier.dart';
import '/data/enums/run_kind.dart';
import '/data/models/app_failure.dart';
import '/data/models/app_response.dart';
import '/data/repos/laptop_repository.dart';
import '/data/repos/library_repository.dart';
import '/data/repos/pairing_repository.dart';
import '/data/repos/status_repository.dart';

/// A phone whose backup can be restored, with what it holds after de-duplication.
class RestoreSource {
  const RestoreSource({
    required this.device,
    required this.items,
    required this.photos,
    required this.videos,
  });

  final DeviceInfo device;
  final List<MediaItem> items;
  final int photos;
  final int videos;
}

/// Before downloading: how many of the phone's own files, those whose size matches a file to
/// restore, have been compared by hash.
class RestoreCheckProgress {
  const RestoreCheckProgress({required this.done, required this.total});

  final int done;
  final int total;
}

class RestoreSummary {
  const RestoreSummary({required this.restored, required this.failed});

  final int restored;
  final int failed;
}

typedef RestoreEngineFactory =
    RestoreEngine Function(
      MemoriesClient client,
      RestoreSink sink,
      Directory tempDir,
    );

abstract class RestoreRepository {
  Stream<RestoreProgress> get progress;

  /// The check of what the phone already has, before the first download.
  Stream<RestoreCheckProgress> get checking;

  /// `GET /library`: the phones that have verified files on the laptop.
  Future<AppResponse<List<RestoreSource>>> loadSources();

  /// Restores [source] into this phone's gallery and albums.
  Future<AppResponse<RestoreSummary>> restore(RestoreSource source);

  /// A restore runs in this isolate right now.
  bool get isRunning;

  /// Stops at any stage: while checking what the phone has, connecting, or downloading.
  void cancel();
}

/// One item per `localId` of a device: the newest one, i.e. the last the laptop's cumulative
/// library recorded (it appends new `localId + sha256` keys, decision 0002). An edited photo keeps
/// its `localId` and gets a new hash; restoring both versions would show the photo twice.
List<MediaItem> latestPerLocalId(Iterable<LibraryItem> items, String deviceId) {
  final byLocalId = <String, MediaItem>{};
  for (final entry in items) {
    if (entry.deviceId != deviceId) continue;
    byLocalId.remove(entry.item.localId);
    byLocalId[entry.item.localId] = entry.item;
  }
  return byLocalId.values.toList();
}

class ImpRestoreRepository implements RestoreRepository {
  ImpRestoreRepository({
    required this._laptop,
    required this._library,
    required this._gallery,
    required this._status,
    required this._tempDir,
    RestoreEngineFactory? engineFactory,
    this._notifier,
    this.stopCheckInterval = const Duration(seconds: 2),
  }) : _engineFactory = engineFactory ?? _defaultEngine;

  /// How often a restore looks for a stop asked from another place ([StatusRepository]).
  final Duration stopCheckInterval;
  final RunNotifier? _notifier;
  bool _running = false;
  int _filesDone = 0;
  int _filesTotal = 0;

  @override
  bool get isRunning => _running;

  final LaptopRepository _laptop;
  final LibraryRepository _library;
  final GalleryService _gallery;
  final StatusRepository _status;
  final Future<Directory> Function() _tempDir;
  final RestoreEngineFactory _engineFactory;
  final StreamController<RestoreProgress> _progress =
      StreamController.broadcast();
  final StreamController<RestoreCheckProgress> _checking =
      StreamController.broadcast();

  RestoreEngine? _engine;
  bool _cancelled = false;

  static RestoreEngine _defaultEngine(
    MemoriesClient client,
    RestoreSink sink,
    Directory tempDir,
  ) => RestoreEngine(client: client, sink: sink, tempDir: tempDir);

  @override
  Stream<RestoreProgress> get progress => _progress.stream;

  @override
  Stream<RestoreCheckProgress> get checking => _checking.stream;

  @override
  void cancel() {
    _cancelled = true;
    _engine?.cancel();
  }

  @override
  Future<AppResponse<List<RestoreSource>>> loadSources() async {
    final connected = await _laptop.connect();
    if (!connected.success) return AppResponse.fail(connected.failure!);
    final client = connected.data!.client;
    try {
      final library = await client.library();
      final sources = <RestoreSource>[];
      for (final device in library.devices) {
        final items = latestPerLocalId(library.items, device.deviceId);
        if (items.isEmpty) continue;
        final photos = items.where((i) => i.type == MediaType.photo).length;
        sources.add(
          RestoreSource(
            device: device,
            items: items,
            photos: photos,
            videos: items.length - photos,
          ),
        );
      }
      return AppResponse.ok(sources);
    } on MemoriesException catch (error) {
      return AppResponse.fail(failureFor(error));
    } on Object catch (error) {
      return AppResponse.fail(AppFailure(FailureKind.unexpected, '$error'));
    } finally {
      client.close();
    }
  }

  @override
  Future<AppResponse<RestoreSummary>> restore(RestoreSource source) async {
    if (_running) {
      return const AppResponse.fail(AppFailure(FailureKind.alreadyRunning));
    }
    _running = true;
    _filesDone = 0;
    _filesTotal = 0;
    try {
      final response = await _restoreOnce(source);
      final failure = response.failure?.kind;
      if (failure != FailureKind.alreadyRunning) {
        await _notifier?.ended(
          RunActivity.restore,
          inApp: true,
          end: response.success
              ? RunEnd.completed
              : failure == FailureKind.cancelled
              ? RunEnd.stoppedByUser
              : RunEnd.stopped,
          done: _filesDone,
          total: _filesTotal,
          saved: response.data?.restored ?? 0,
        );
      }
      return response;
    } finally {
      _running = false;
    }
  }

  void _onProgress(RestoreProgress event) {
    _filesDone = event.filesDone;
    _filesTotal = event.filesTotal;
    _notifier?.progress(
      RunActivity.restore,
      inApp: true,
      done: event.filesDone,
      total: event.filesTotal,
    );
    _progress.add(event);
  }

  Future<AppResponse<RestoreSummary>> _restoreOnce(RestoreSource source) async {
    if (_engine != null) {
      return const AppResponse.fail(AppFailure(FailureKind.alreadyRunning));
    }
    final lock = await _status.acquireLock(kind: RunKind.restore);
    if (lock == null) {
      return const AppResponse.fail(AppFailure(FailureKind.alreadyRunning));
    }
    _cancelled = false;
    final stopWatch = Timer.periodic(stopCheckInterval, (_) async {
      if (!_cancelled && await lock.stopRequested()) cancel();
    });
    MemoriesClient? client;
    try {
      if (await _gallery.requestAccess() == GalleryAccess.denied) {
        return const AppResponse.fail(AppFailure(FailureKind.galleryDenied));
      }
      // What this phone already has, by content: those files are not downloaded again. Only
      // files whose size matches one to restore are hashed, so a full gallery starts in seconds.
      final present = await _library.presentSha256(
        sizes: {for (final item in source.items) item.size},
        isCancelled: () => _cancelled,
        onProgress: (done, total) {
          if (!_checking.isClosed) {
            _checking.add(RestoreCheckProgress(done: done, total: total));
          }
        },
      );
      if (!present.success) return AppResponse.fail(present.failure!);
      if (_cancelled) {
        return const AppResponse.fail(AppFailure(FailureKind.cancelled));
      }

      final connected = await _laptop.connect();
      if (!connected.success) return AppResponse.fail(connected.failure!);
      client = connected.data!.client;
      if (_cancelled) {
        return const AppResponse.fail(AppFailure(FailureKind.cancelled));
      }

      final engine = _engineFactory(
        client,
        GalleryRestoreSink(
          gallery: _gallery,
          library: _library,
          present: present.data!,
        ),
        await _tempDir(),
      );
      _engine = engine;
      if (_cancelled) engine.cancel();
      final subscription = engine.progress.listen(_onProgress);
      final RestoreRunResult result;
      try {
        result = await engine.run(source.items);
      } finally {
        await subscription.cancel();
        await engine.dispose();
      }
      return switch (result.outcome) {
        RestoreOutcome.completed => AppResponse.ok(
          RestoreSummary(
            restored: result.restored.length,
            failed: result.failedSha256.length,
          ),
        ),
        RestoreOutcome.laptopUnreachable => const AppResponse.fail(
          AppFailure(FailureKind.laptopNotFound),
        ),
        RestoreOutcome.unauthorized => const AppResponse.fail(
          AppFailure(FailureKind.notPaired),
        ),
        RestoreOutcome.certificateMismatch => const AppResponse.fail(
          AppFailure(FailureKind.notYourLaptop),
        ),
        RestoreOutcome.cancelled => const AppResponse.fail(
          AppFailure(FailureKind.cancelled),
        ),
        RestoreOutcome.phoneStorageFull => const AppResponse.fail(
          AppFailure(FailureKind.phoneStorageFull),
        ),
        RestoreOutcome.protocolError => const AppResponse.fail(
          AppFailure(FailureKind.protocolError),
        ),
      };
    } on Object catch (error) {
      return AppResponse.fail(AppFailure(FailureKind.unexpected, '$error'));
    } finally {
      stopWatch.cancel();
      client?.close();
      _engine = null;
      await _library.closeCache();
      await lock.release();
    }
  }
}

/// Saves verified downloads into the gallery and their albums, and records their hash so the
/// next inventory lists them, which makes them count as verified on this phone too.
class GalleryRestoreSink implements RestoreSink {
  GalleryRestoreSink({
    required this._gallery,
    required this._library,
    required this._present,
  });

  final GalleryService _gallery;
  final LibraryRepository _library;
  final Set<String> _present;

  @override
  Future<bool> has(String sha256) async => _present.contains(sha256);

  @override
  Future<void> save(File verifiedFile, MediaItem item) async {
    final length = await verifiedFile.length();
    final saved = await _gallery.save(
      verifiedFile,
      kind: item.type == MediaType.video
          ? GalleryMediaKind.video
          : GalleryMediaKind.photo,
      filename: item.originalFilename,
      takenAt: item.takenAt,
      albums: item.albums,
    );
    // The gallery may re-encode or not report the size yet: then the next scan hashes it instead
    // of trusting the downloaded hash for a file that is not byte-identical.
    if (saved.size == item.size && length == item.size) {
      await _library.remember(saved, item.sha256, length);
    }
    _present.add(item.sha256);
  }
}
