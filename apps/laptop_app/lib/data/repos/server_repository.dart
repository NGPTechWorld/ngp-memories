import 'dart:async';
import 'dart:io';

import 'package:get/get.dart';
import 'package:memories_server/memories_server.dart';
import 'package:path/path.dart' as p;

import 'package:laptop_app/core/services/network/lan_address_picker.dart';
import 'package:laptop_app/core/services/server/service_advertiser.dart';
import 'package:laptop_app/core/services/settings/json_file_store.dart';
import 'package:laptop_app/data/entity/device_summary.dart';
import 'package:laptop_app/data/entity/gallery_item.dart';
import 'package:laptop_app/data/entity/lan_address.dart';
import 'package:laptop_app/data/entity/laptop_settings.dart';
import 'package:laptop_app/data/entity/pairing_code.dart';
import 'package:laptop_app/data/entity/server_status.dart';
import 'package:laptop_app/data/models/app_failure.dart';
import 'package:laptop_app/data/models/app_response.dart';

/// The embedded backup server: the only code that touches `MemoriesServer`.
abstract class ServerRepository {
  /// Null while stopped.
  ServerStatus? get status;

  /// Survives restarts: listeners stay subscribed when settings restart the server.
  Stream<ServerEvent> get events;

  /// Emits the new status after every start and null after every stop.
  Stream<ServerStatus?> get statusChanges;

  /// Stops any running server, then starts one for [settings]. When the port is taken it falls
  /// back to a free one (see [ServerStatus.portFellBack]).
  Future<AppResponse<ServerStatus>> start(LaptopSettings settings);

  Future<AppResponse<bool>> stop();

  /// The user saw the "certificate replaced, pair again" notice; stop showing it.
  Future<AppResponse<bool>> dismissCertificateNotice();

  /// A fresh single-use QR code for [host]; any earlier code stops working.
  AppResponse<PairingCode> createPairingCode(String host);

  /// Addresses phones could reach, best first.
  Future<AppResponse<List<LanAddress>>> lanAddresses();

  /// Active paired devices with their coverage.
  AppResponse<List<DeviceSummary>> devices();

  Future<AppResponse<bool>> removeDevice(String deviceId);

  /// The verified files of every device in the library (removed ones included), read from the
  /// index. Read only; paths are not resolved yet.
  AppResponse<LibrarySnapshot> librarySnapshot();

  /// `<library>/.ngp/index`, for "open folder" on the corrupt-index screen.
  String indexFolderOf(String libraryPath);
}

class ImpServerRepository extends GetxService implements ServerRepository {
  ImpServerRepository({
    required this._certificateDir,
    required this._advertiser,
    this._state,
    Future<List<InterfaceInfo>> Function()? interfaces,
    this._picker = const LanAddressPicker(),
    DateTime Function()? now,
    InternetAddress? bindAddress,
  }) : _interfaces = interfaces ?? LanAddressPicker.systemInterfaces,
       _now = now ?? (() => DateTime.now().toUtc()),
       _bindAddress = bindAddress ?? InternetAddress.anyIPv4;

  final Directory _certificateDir;
  final ServiceAdvertiser _advertiser;
  final JsonFileStore? _state;
  final Future<List<InterfaceInfo>> Function() _interfaces;
  final LanAddressPicker _picker;
  final DateTime Function() _now;
  final InternetAddress _bindAddress;

  final StreamController<ServerEvent> _events = StreamController.broadcast();
  final StreamController<ServerStatus?> _statusChanges =
      StreamController.broadcast();
  MemoriesServer? _server;
  StreamSubscription<ServerEvent>? _forward;
  ServerStatus? _status;

  @override
  ServerStatus? get status => _status;

  @override
  Stream<ServerEvent> get events => _events.stream;

  @override
  Stream<ServerStatus?> get statusChanges => _statusChanges.stream;

  @override
  String indexFolderOf(String libraryPath) =>
      p.join(libraryPath, '.ngp', 'index');

  @override
  Future<AppResponse<ServerStatus>> start(LaptopSettings settings) async {
    await stop();
    final root = Directory(settings.libraryPath);
    if (!await _isWritable(root)) {
      return AppResponse.fail(
        AppFailure(FailureCode.libraryUnavailable, detail: root.path),
      );
    }
    final state = await _state?.read() ?? const <String, Object?>{};
    final lastBound = state[_lastBoundPortKey];
    final MemoriesServer server;
    try {
      // One start: the certificate is loaded once, so a port fallback keeps the regenerated flag.
      // The port the last fallback got comes first, so a phone's last known host:port still works.
      server = await MemoriesServer.start(
        libraryRoot: root,
        configDir: _certificateDir,
        laptopName: settings.laptopName,
        port: settings.port,
        fallbackPorts: [
          if (lastBound is int && lastBound > 0 && lastBound != settings.port)
            lastBound,
          0,
        ],
        address: _bindAddress,
      );
    } on IndexCorruptException catch (error) {
      return AppResponse.fail(
        AppFailure(FailureCode.indexCorrupt, detail: error.file.path),
      );
    } on CertificateUnreadableException catch (error) {
      return AppResponse.fail(
        AppFailure(FailureCode.certificateUnreadable, detail: error.file.path),
      );
    } on FileSystemException catch (error) {
      return AppResponse.fail(
        AppFailure(FailureCode.libraryUnavailable, detail: error.path),
      );
    } on Object {
      return AppResponse.fail(const AppFailure(FailureCode.serverStartFailed));
    }
    _server = server;
    _forward = server.events.listen(_events.add);
    var advertising = false;
    try {
      await _advertiser.start(
        name: settings.laptopName,
        port: server.port,
        attributes: {
          'name': settings.laptopName,
          'cert_sha256': server.certificateSha256,
        },
      );
      advertising = true;
    } on Object {
      // Phones still reach the laptop through the QR address; the status card says so.
    }
    final regeneratedAt = server.certificateRegenerated
        ? _now()
        : DateTime.tryParse('${state[_certRegeneratedAtKey]}')?.toUtc();
    await _writeState({
      if (server.port != settings.port) _lastBoundPortKey: server.port,
      if (regeneratedAt != null)
        _certRegeneratedAtKey: regeneratedAt.toIso8601String(),
    });
    final status = ServerStatus(
      port: server.port,
      requestedPort: settings.port,
      libraryPath: root.path,
      laptopName: settings.laptopName,
      certificateSha256: server.certificateSha256,
      isAdvertising: advertising,
      certificateRegeneratedAt: regeneratedAt,
    );
    _status = status;
    _statusChanges.add(status);
    return AppResponse.ok(status);
  }

  static const _lastBoundPortKey = 'last_bound_port';
  static const _certRegeneratedAtKey = 'cert_regenerated_at';

  /// Best effort: these are hints, losing them only costs a re-shown notice or a new port.
  Future<void> _writeState(Map<String, Object?> values) async {
    try {
      await _state?.write(values);
    } on Object {
      // Ignored, see above.
    }
  }

  @override
  Future<AppResponse<bool>> dismissCertificateNotice() async {
    final state = await _state?.read() ?? <String, Object?>{};
    await _writeState({...state}..remove(_certRegeneratedAtKey));
    final status = _status;
    if (status != null) {
      _status = status.withoutCertificateNotice();
      _statusChanges.add(_status);
    }
    return AppResponse.ok(true);
  }

  static Future<bool> _isWritable(Directory root) async {
    try {
      final probe = File(p.join(root.path, '.ngp', '.write-test'));
      await probe.parent.create(recursive: true);
      await probe.writeAsString('ok', flush: true);
      await probe.delete();
      return true;
    } on FileSystemException {
      return false;
    }
  }

  @override
  Future<AppResponse<bool>> stop() async {
    final server = _server;
    _server = null;
    _status = null;
    await _forward?.cancel();
    _forward = null;
    try {
      await _advertiser.stop();
    } on Object {
      // Nothing to undo.
    }
    if (server == null) return AppResponse.ok(false);
    _statusChanges.add(null);
    try {
      await server.close();
    } on Object {
      // The socket is gone either way.
    }
    return AppResponse.ok(true);
  }

  @override
  AppResponse<PairingCode> createPairingCode(String host) {
    final server = _server;
    if (server == null) return _notRunning();
    final payload = server.pairingPayload(host: host);
    return AppResponse.ok(
      PairingCode(
        payload: payload.encode(),
        host: host,
        expiresAt: _now().add(server.pairing.tokenLifetime),
      ),
    );
  }

  @override
  Future<AppResponse<List<LanAddress>>> lanAddresses() async {
    try {
      return AppResponse.ok(_picker.pick(await _interfaces()));
    } on Object {
      return AppResponse.ok(const []);
    }
  }

  @override
  AppResponse<List<DeviceSummary>> devices() {
    final server = _server;
    if (server == null) return _notRunning();
    return AppResponse.ok([
      for (final device in server.index.devices)
        DeviceSummary(
          deviceId: device.deviceId,
          deviceName: device.deviceName,
          platform: device.platform,
          coverage: server.coverageFor(device.deviceId),
          itemCount: server.index.itemsFor(device.deviceId).length,
          lastSeenAt: device.lastSeenAt,
          lastInventoryAt: device.lastInventoryAt,
          permissionLimited: device.permissionLimited,
        ),
    ]);
  }

  @override
  Future<AppResponse<bool>> removeDevice(String deviceId) async {
    final server = _server;
    if (server == null) return _notRunning();
    try {
      return AppResponse.ok(await server.removeDevice(deviceId));
    } on Object {
      return AppResponse.fail(const AppFailure(FailureCode.unknown));
    }
  }

  @override
  AppResponse<LibrarySnapshot> librarySnapshot() {
    final server = _server;
    final status = _status;
    if (server == null || status == null) return _notRunning();
    return AppResponse.ok(
      LibrarySnapshot(
        libraryPath: status.libraryPath,
        owners: [
          for (final owner in server.index.libraryOwners)
            LibraryOwnerFiles(
              deviceId: owner.deviceId,
              deviceName: owner.deviceName,
              platform: owner.platform,
              isRemoved: owner.isRemoved,
              files: [
                for (final file in server.index.verifiedFilesFor(
                  owner.deviceId,
                ))
                  LibraryFileRef(
                    relativePath: file.relativePath,
                    item: file.item,
                    lastSeenAt: file.lastSeenAt,
                  ),
              ],
            ),
        ],
      ),
    );
  }

  AppResponse<T> _notRunning<T>() =>
      AppResponse.fail(const AppFailure(FailureCode.serverNotRunning));

  @override
  void onClose() {
    unawaited(
      stop().whenComplete(() {
        _events.close();
        _statusChanges.close();
      }),
    );
    super.onClose();
  }
}
