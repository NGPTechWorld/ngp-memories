import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:math';
import 'dart:typed_data';

import 'package:path/path.dart' as p;

import 'package:memories_core/memories_core.dart';
import 'package:shelf/shelf.dart';
import 'package:shelf_router/shelf_router.dart';

import '../index/library_index.dart';
import 'error_middleware.dart';
import '../pairing/pairing_service.dart';
import '../server_event.dart';
import '../storage/library_layout.dart';
import '../util/async_lock.dart';

class MemoriesApi {
  MemoriesApi({
    required this._layout,
    required this._index,
    required this._pairing,
    required this._laptopName,
    this._toLocal,
    DateTime Function()? now,
    this._bodyIdleTimeout = const Duration(seconds: 30),
    this._maxJsonBodyBytes = 32 * 1024 * 1024,
    InternetAddress? Function(Request request)? remoteAddressOf,
  }) : _now = now ?? DateTime.now,
       _remoteAddressOf = remoteAddressOf ?? _connectionAddress {
    _router
      ..post('$kApiPrefix/pair', _pair)
      ..get('$kApiPrefix/ping', _authed(_ping))
      ..put('$kApiPrefix/inventory', _authed(_inventory))
      ..get('$kApiPrefix/library', _authed(_library))
      ..get('$kApiPrefix/blobs/<sha>', _authedSha(_status))
      ..patch('$kApiPrefix/blobs/<sha>', _authedSha(_upload))
      ..get('$kApiPrefix/blobs/<sha>/content', _authedSha(_content));
  }

  final LibraryLayout _layout;
  final LibraryIndex _index;
  final PairingService _pairing;
  final String _laptopName;
  final DateTime Function(DateTime utc)? _toLocal;
  final DateTime Function() _now;

  /// The caller's address; null when the request did not come through a socket (unit tests).
  final InternetAddress? Function(Request request) _remoteAddressOf;

  static InternetAddress? _connectionAddress(Request request) =>
      (request.context['shelf.io.connection_info'] as HttpConnectionInfo?)
          ?.remoteAddress;

  /// Longest wait for the next body chunk before an upload counts as interrupted.
  final Duration _bodyIdleTimeout;

  /// Largest JSON body accepted by `/pair` and `/inventory`; more is `413 too_large`.
  final int _maxJsonBodyBytes;

  /// Largest `/pair` body.
  static const int _maxPairBodyBytes = 4 * 1024;
  final Router _router = Router();
  final StreamController<ServerEvent> _events = StreamController.broadcast();

  /// Locking: [LibraryIndex] serialises every single index write itself. This lock only makes the
  /// verify sequence (reserve a destination, rename the partial into it, record the blob) atomic
  /// relative to other verifies, so two files never reserve the same name. It is always taken
  /// before the index lock and never from inside the index, so the two cannot deadlock.
  final AsyncLock _verifyLock = AsyncLock();
  final Map<String, AsyncLock> _uploadLocks = {};
  late final Handler _handler = const Pipeline()
      .addMiddleware(_localNetworkOnly)
      .addMiddleware(_trackInFlight)
      .addMiddleware(errorMiddleware())
      .addHandler(_router.call);

  int _inFlight = 0;
  bool _closing = false;
  Completer<void>? _drained;

  /// The laptop only answers devices on the local network: anything else gets a bare 403, before
  /// any handler runs and with nothing in the body or the log about why.
  Handler _localNetworkOnly(Handler inner) => (request) {
    final remote = _remoteAddressOf(request);
    if (remote != null && !isLocalNetworkAddress(remote)) {
      return Response(403);
    }
    return inner(request);
  };

  /// Counts running requests so [drain] can wait for them; refuses new ones once closing.
  Handler _trackInFlight(Handler inner) => (request) async {
    if (_closing) {
      return _error(503, 'shutting_down', 'The laptop is restarting.');
    }
    _inFlight++;
    try {
      return await inner(request);
    } finally {
      _inFlight--;
      if (_inFlight == 0) _drained?.complete();
      if (_inFlight == 0) _drained = null;
    }
  };

  /// Stops taking requests and waits up to [timeout] for the running ones. True when all ended.
  Future<bool> drain(Duration timeout) async {
    _closing = true;
    if (_inFlight == 0) return true;
    final drained = _drained ??= Completer<void>();
    try {
      await drained.future.timeout(timeout);
      return true;
    } on TimeoutException {
      return false;
    }
  }

  Handler get handler => _handler;
  Stream<ServerEvent> get events => _events.stream;

  /// Announces that the laptop user removed [deviceId] (see `MemoriesServer.removeDevice`).
  void emitRemoved(String deviceId) {
    if (_events.isClosed) return;
    _events.add(ServerEvent(type: ServerEventType.removed, deviceId: deviceId));
  }

  Future<void> close() => _events.close();

  // ---- helpers -------------------------------------------------------------------------------

  static final _shaPattern = RegExp(r'^[0-9a-f]{64}$');

  Response _json(int status, Object? body) => Response(
    status,
    body: jsonEncode(body),
    headers: {'content-type': 'application/json'},
  );

  Response _error(
    int status,
    String code,
    String message, [
    Map<String, Object?> extra = const {},
  ]) => _json(status, {
    ...ApiError(code: code, message: message).toMap(),
    ...extra,
  });

  Handler _authed(FutureOr<Response> Function(Request, DeviceRecord) inner) =>
      (request) {
        final device = _pairing.authenticate(request.headers['authorization']);
        if (device == null) {
          return _error(401, 'unauthorized', 'Pair this phone again.');
        }
        _seen(device);
        return inner(request, device);
      };

  FutureOr<Response> Function(Request, String) _authedSha(
    FutureOr<Response> Function(Request, DeviceRecord, String) inner,
  ) => (request, sha) {
    final device = _pairing.authenticate(request.headers['authorization']);
    if (device == null) {
      return _error(401, 'unauthorized', 'Pair this phone again.');
    }
    _seen(device);
    if (!_shaPattern.hasMatch(sha)) {
      return _error(400, 'bad_sha256', 'Malformed hash.');
    }
    return inner(request, device, sha);
  };

  /// Memory only; `PUT /inventory` persists it, so pings and chunks never rewrite devices.json.
  void _seen(DeviceRecord device) =>
      unawaited(_index.recordSeen(device.deviceId, _now()));

  /// Reads a JSON object body, or returns null when it is larger than [maxBytes] (default
  /// [_maxJsonBodyBytes]).
  Future<Map<String, Object?>?> _readJson(
    Request request, {
    int? maxBytes,
  }) async {
    final cap = maxBytes ?? _maxJsonBodyBytes;
    final declared = request.contentLength;
    if (declared != null && declared > cap) return null;
    final bytes = BytesBuilder(copy: false);
    await for (final chunk in request.read()) {
      if (bytes.length + chunk.length > cap) return null;
      bytes.add(chunk);
    }
    return jsonDecode(utf8.decode(bytes.takeBytes())) as Map<String, Object?>;
  }

  /// The device was removed on the laptop (now or while this request was running).
  Response _revoked() => _error(401, 'unauthorized', 'Pair this phone again.');

  static final Object _revokedMarker = Object();

  Response _tooLarge() =>
      _error(413, 'too_large', 'The request body is too large.');

  static bool _validItem(MediaItem item) =>
      _shaPattern.hasMatch(item.sha256) &&
      item.size >= 0 &&
      item.originalFilename.isNotEmpty;

  Response _badRequest() =>
      _error(400, 'bad_request', 'The request body is malformed.');

  Future<T> _withUploadLock<T>(String sha, Future<T> Function() action) async {
    final lock = _uploadLocks.putIfAbsent(sha, AsyncLock.new);
    try {
      return await lock.synchronized(action);
    } finally {
      if (!lock.isBusy) _uploadLocks.remove(sha);
    }
  }

  MediaItem? _inventoryItem(DeviceRecord device, String sha) {
    for (final item in _index.itemsFor(device.deviceId)) {
      if (item.sha256 == sha) return item;
    }
    return null;
  }

  Future<int> _partialLength(String sha) async {
    final file = _layout.partialFile(sha);
    return await file.exists() ? file.length() : 0;
  }

  Future<BlobStatus> _statusOf(String sha, int knownSize) async {
    final blob = _index.blob(sha);
    if (blob != null && blob.state == BlobState.verified) {
      return BlobStatus(
        state: BlobState.verified,
        receivedBytes: blob.size,
        size: blob.size,
      );
    }
    if (await _layout.partialFile(sha).exists()) {
      return BlobStatus(
        state: BlobState.receiving,
        receivedBytes: await _partialLength(sha),
        size: knownSize,
      );
    }
    if (blob != null && blob.state == BlobState.corrupt) {
      return BlobStatus(
        state: BlobState.corrupt,
        receivedBytes: 0,
        size: knownSize,
      );
    }
    return BlobStatus(
      state: BlobState.missing,
      receivedBytes: 0,
      size: knownSize,
    );
  }

  void _emit(
    ServerEventType type,
    DeviceRecord device, {
    String? sha,
    int? received,
    int? size,
  }) {
    if (_events.isClosed) return;
    _events.add(
      ServerEvent(
        type: type,
        deviceId: device.deviceId,
        sha256: sha,
        receivedBytes: received,
        size: size,
      ),
    );
  }

  static bool _isDiskFull(FileSystemException error) => isDiskFull(error);

  // ---- routes --------------------------------------------------------------------------------

  Future<Response> _pair(Request request) async {
    final PairRequest pairRequest;
    try {
      // A pairing request is three short strings; anything bigger is not a phone.
      final body = await _readJson(
        request,
        maxBytes: min(_maxPairBodyBytes, _maxJsonBodyBytes),
      );
      if (body == null) return _tooLarge();
      pairRequest = PairRequest.fromMap(body);
    } on Object {
      return _badRequest();
    }
    final result = await _pairing.pair(pairRequest);
    if (result == null) {
      return _error(
        403,
        'pairing_token_invalid',
        'Scan a new code on the laptop.',
      );
    }
    _emit(ServerEventType.paired, result.device);
    return _json(
      200,
      PairResponse(
        deviceId: result.device.deviceId,
        deviceToken: result.deviceToken,
        laptopName: _laptopName,
      ).toMap(),
    );
  }

  Response _ping(Request request, DeviceRecord device) => _json(
    200,
    PingResponse(laptopName: _laptopName, libraryReady: true).toMap(),
  );

  Future<Response> _inventory(Request request, DeviceRecord device) async {
    final InventoryRequest inventory;
    try {
      final body = await _readJson(request);
      if (body == null) return _tooLarge();
      inventory = InventoryRequest.fromMap(body);
    } on Object {
      return _badRequest();
    }
    final items = inventory.items;
    if (!items.every(_validItem)) return _badRequest();
    // Checked again under the index write lock: the device may have been removed while its body
    // was still arriving. The write also saves lastInventoryAt and the in-memory lastSeenAt.
    if (!await _index.setInventory(
      device.deviceId,
      items,
      requireActive: true,
      permissionLimited: inventory.permissionLimited,
      at: _now(),
    )) {
      return _revoked();
    }
    final states = <String, BlobState>{};
    for (final item in items) {
      states[item.sha256] = (await _statusOf(item.sha256, item.size)).state;
    }
    _emit(ServerEventType.inventory, device);
    return _json(200, InventoryResponse(states: states).toMap());
  }

  Response _library(Request request, DeviceRecord device) {
    final verified = _index.verifiedSha256;
    final items = <LibraryItem>[
      for (final owner in _index.libraryOwners)
        for (final entry in _index.libraryEntriesFor(owner.deviceId))
          if (verified.contains(entry.item.sha256))
            LibraryItem(
              deviceId: owner.deviceId,
              item: entry.item,
              lastSeenAt: entry.lastSeenAt,
            ),
    ];
    return _json(
      200,
      LibraryResponse(
        devices: _index.libraryOwners.map((owner) => owner.toInfo()).toList(),
        items: items,
      ).toMap(),
    );
  }

  Future<Response> _status(
    Request request,
    DeviceRecord device,
    String sha,
  ) async {
    final size =
        _inventoryItem(device, sha)?.size ?? _index.blob(sha)?.size ?? 0;
    return _json(200, (await _statusOf(sha, size)).toMap());
  }

  Future<Response> _upload(Request request, DeviceRecord device, String sha) =>
      _withUploadLock(sha, () => _uploadLocked(request, device, sha));

  Response _diskFull() => _error(507, 'disk_full', 'The laptop disk is full.');

  Future<Response> _uploadLocked(
    Request request,
    DeviceRecord device,
    String sha,
  ) async {
    // The device may have been removed while this request waited for the upload lock.
    if (!_index.isActive(device.deviceId)) return _revoked();
    final item = _inventoryItem(device, sha);
    if (item == null) {
      return _error(
        400,
        'not_in_inventory',
        'Send the inventory before uploading.',
      );
    }
    if (_index.blob(sha)?.state == BlobState.verified) {
      return _json(200, (await _statusOf(sha, item.size)).toMap());
    }
    final offset = int.tryParse(request.headers['upload-offset'] ?? '');
    final length = int.tryParse(request.headers['upload-length'] ?? '');
    if (offset == null || length == null || length != item.size) {
      return _error(
        400,
        'bad_upload_headers',
        'upload-offset and upload-length are required.',
      );
    }
    final current = await _partialLength(sha);
    if (offset != current) {
      return _error(409, 'offset_mismatch', 'Resume from received_bytes.', {
        'received_bytes': current,
      });
    }

    final partial = _layout.partialFile(sha);
    await partial.parent.create(recursive: true);
    final sink = await partial.open(mode: FileMode.append);
    var written = current;
    var tooLarge = false;
    try {
      await for (final chunk in request.read().timeout(_bodyIdleTimeout)) {
        if (written + chunk.length > length) {
          tooLarge = true;
          break;
        }
        await sink.writeFrom(chunk);
        written += chunk.length;
      }
    } on FileSystemException catch (error) {
      await sink.close();
      if (_isDiskFull(error)) return _diskFull();
      rethrow;
    } on Object {
      // The connection was cut mid-chunk. Keep what arrived; the phone asks for the offset.
      await sink.close();
      return _error(400, 'body_interrupted', 'Upload interrupted.');
    }
    if (tooLarge) {
      await sink.truncate(current);
      await sink.close();
      return _error(400, 'too_large', 'More bytes than upload-length.');
    }
    try {
      // A complete file is hashed and moved into the library next: get it onto the disk first so
      // a verified file survives a power cut.
      if (written == length) await sink.flush();
      await sink.close();
    } on FileSystemException catch (error) {
      if (_isDiskFull(error)) return _diskFull();
      rethrow;
    }

    // Removed while the body was arriving: keep the bytes (another phone may list the same file)
    // but record nothing for this device.
    if (!_index.isActive(device.deviceId)) return _revoked();

    if (written < length) {
      _emit(
        ServerEventType.chunk,
        device,
        sha: sha,
        received: written,
        size: length,
      );
      return _json(
        200,
        BlobStatus(
          state: BlobState.receiving,
          receivedBytes: written,
          size: length,
        ).toMap(),
      );
    }
    try {
      return await _verify(device, item, partial);
    } on FileSystemException catch (error) {
      if (_isDiskFull(error)) return _diskFull();
      rethrow;
    }
  }

  /// Re-reads the finished file from disk; only a matching SHA-256 makes it verified.
  Future<Response> _verify(
    DeviceRecord device,
    MediaItem item,
    File partial,
  ) async {
    // Hashing is slow and only touches this sha's partial, so it runs outside _verifyLock.
    final actual = await sha256OfFile(partial);
    if (actual != item.sha256) {
      // The per-sha upload lock already guards this partial; putBlob serialises itself.
      await partial.delete();
      final recorded = await _index.putBlob(
        BlobRecord(
          sha256: item.sha256,
          size: item.size,
          state: BlobState.corrupt,
        ),
        requireActiveDevice: device.deviceId,
      );
      if (!recorded) return _revoked();
      _emit(ServerEventType.corrupt, device, sha: item.sha256, size: item.size);
      return _json(
        200,
        BlobStatus(
          state: BlobState.corrupt,
          receivedBytes: 0,
          size: item.size,
        ).toMap(),
      );
    }
    final failure = await _verifyLock.synchronized<Object?>(() async {
      if (!_index.isActive(device.deviceId)) return _revokedMarker;
      final destination = await _layout.reserveDestination(
        deviceName: device.deviceName,
        item: item,
        toLocal: _toLocal,
      );
      await partial.rename(destination.path);
      Future<void> putBack() async {
        // Not recorded: put the file back so the phone can finish with an empty PATCH.
        try {
          await destination.rename(partial.path);
        } on Object {
          // Leave it; the next upload attempt sees no partial and starts over.
        }
      }

      try {
        final recorded = await _index.putBlob(
          BlobRecord(
            sha256: item.sha256,
            size: item.size,
            state: BlobState.verified,
            relativePath: _layout.relativePath(destination),
          ),
          requireActiveDevice: device.deviceId,
        );
        if (!recorded) {
          await putBack();
          return _revokedMarker;
        }
      } on Object catch (error) {
        await putBack();
        return error;
      }
      try {
        await _index.writeAlbumsFile();
      } on Object {
        // The blob is verified and recorded. albums.json is rewritten on the next change.
      }
      return null;
    });
    if (identical(failure, _revokedMarker)) return _revoked();
    if (failure != null) {
      if (failure is FileSystemException && _isDiskFull(failure)) {
        return _diskFull();
      }
      return _error(
        500,
        'index_write_failed',
        'The laptop could not save its index.',
      );
    }
    _emit(
      ServerEventType.verified,
      device,
      sha: item.sha256,
      received: item.size,
      size: item.size,
    );
    return _json(
      200,
      BlobStatus(
        state: BlobState.verified,
        receivedBytes: item.size,
        size: item.size,
      ).toMap(),
    );
  }

  Future<Response> _content(
    Request request,
    DeviceRecord device,
    String sha,
  ) async {
    final blob = _index.blob(sha);
    if (blob == null ||
        blob.state != BlobState.verified ||
        blob.relativePath == null) {
      return _error(404, 'not_found', 'This file is not on the laptop.');
    }
    final file = File(
      p.joinAll([_layout.root.path, ...blob.relativePath!.split('/')]),
    );
    final int size;
    try {
      size = await file.length();
    } on FileSystemException {
      return _error(404, 'not_found', 'This file is not on the laptop.');
    }
    final match = RegExp(
      r'^bytes=(\d+)-$',
    ).firstMatch(request.headers['range'] ?? '');
    if (match == null) {
      return Response.ok(
        file.openRead(),
        headers: {
          'content-type': 'application/octet-stream',
          'content-length': '$size',
        },
      );
    }
    final start = int.parse(match.group(1)!);
    if (start >= size) {
      // The file on the laptop is shorter than the item (edited or truncated in the library).
      return Response(
        416,
        body: jsonEncode({
          'code': 'range_not_satisfiable',
          'message': 'The file on the laptop is shorter than expected.',
        }),
        headers: {
          'content-type': 'application/json',
          'content-range': 'bytes */$size',
        },
      );
    }
    return Response(
      206,
      body: file.openRead(start),
      headers: {
        'content-type': 'application/octet-stream',
        'content-length': '${size - start}',
        'content-range': 'bytes $start-${size - 1}/$size',
      },
    );
  }
}
