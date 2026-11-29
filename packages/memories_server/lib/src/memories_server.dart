import 'dart:async';
import 'dart:io';

import 'package:memories_core/memories_core.dart';
import 'package:shelf/shelf_io.dart' as shelf_io;

import 'http/memories_api.dart';
import 'index/library_index.dart';
import 'pairing/pairing_service.dart';
import 'server_event.dart';
import 'storage/library_layout.dart';
import 'tls/certificate_bundle.dart';

/// The whole laptop side: HTTPS on [port], the library on disk, pairing and coverage.
class MemoriesServer {
  MemoriesServer._(
    this._http,
    this._api,
    this.index,
    this.pairing,
    this._certificate,
    this._laptopName,
  );

  final HttpServer _http;
  final MemoriesApi _api;
  final LibraryIndex index;
  final PairingService pairing;
  final CertificateBundle _certificate;
  final String _laptopName;

  static Future<MemoriesServer> start({
    required Directory libraryRoot,
    required Directory configDir,
    required String laptopName,
    int port = 0,

    /// Tried in order when [port] cannot be bound (taken); `0` means any free port.
    List<int> fallbackPorts = const [],
    InternetAddress? address,
  }) async {
    final layout = LibraryLayout(libraryRoot);
    final index = await LibraryIndex.open(layout);
    final pairing = PairingService(index);
    final certificate = await CertificateBundle.loadOrCreate(
      configDir,
      commonName: laptopName,
    );
    final api = MemoriesApi(
      layout: layout,
      index: index,
      pairing: pairing,
      laptopName: laptopName,
    );
    // Index and certificate are loaded once; only the bind is retried, so a fallback keeps
    // certificateRegenerated (a second start would load the new pair and report false).
    final context = certificate.toSecurityContext();
    final ports = [port, ...fallbackPorts];
    HttpServer? http;
    for (var i = 0; http == null; i++) {
      try {
        http = await shelf_io.serve(
          api.handler,
          address ?? InternetAddress.anyIPv4,
          ports[i],
          securityContext: context,
        );
      } on SocketException {
        if (i == ports.length - 1) rethrow;
      }
    }
    return MemoriesServer._(http, api, index, pairing, certificate, laptopName);
  }

  int get port => _http.port;
  String get certificateSha256 => _certificate.sha256;

  /// True when the stored certificate was unreadable and a new one was made on this start: every
  /// paired phone pinned the old fingerprint and has to pair again.
  bool get certificateRegenerated => _certificate.regenerated;
  Stream<ServerEvent> get events => _api.events;

  /// Revokes a paired device: its token is refused from now on (401). Its files and library stay,
  /// and restore keeps offering them (decision 0003). False when unknown or already removed.
  /// Emits a `removed` event when it removed one.
  Future<bool> removeDevice(String deviceId) async {
    final removed = await index.removeDevice(deviceId);
    if (removed) _api.emitRemoved(deviceId);
    return removed;
  }

  Coverage coverageFor(String deviceId) => const CoverageCalculator().compute(
    items: index.itemsFor(deviceId),
    verifiedSha256: index.verifiedSha256,
  );

  QrPayload pairingPayload({required String host}) => QrPayload(
    host: host,
    port: port,
    certSha256: certificateSha256,
    pairingToken: pairing.issuePairingToken(),
    laptopName: _laptopName,
  );

  /// Stops taking connections, waits up to [drainTimeout] for running requests (an upload's
  /// verify, an inventory write), then cuts what is left and waits for the index to finish its
  /// queued writes. A new server on the same library can then open the index without two
  /// instances writing the same files.
  ///
  /// A request still running after the timeout has its connection cut; its body stream errors, so
  /// it ends soon after. [cutGrace] bounds that second wait.
  ///
  /// When everything drained, open connections are not cut: the last responses may still be on
  /// their way out, and any further request on a kept-alive connection gets `503` without
  /// touching the index.
  Future<void> close({
    Duration drainTimeout = const Duration(seconds: 30),
    Duration cutGrace = const Duration(seconds: 5),
  }) async {
    // Stop accepting new connections; running ones may finish. (This future completes as soon as
    // the listening socket is closed, not when the connections are, so it is not awaited.)
    unawaited(_http.close().then((_) {}, onError: (Object _) {}));
    final drained = await _api.drain(drainTimeout);
    if (!drained) {
      await _http.close(force: true);
      await _api.drain(cutGrace);
    }
    await index.idle();
    await _api.close();
  }
}
