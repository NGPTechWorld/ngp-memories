import 'package:memories_core/memories_core.dart';

import '/core/services/cache/cache_keys.dart';
import '/core/services/cache/cache_service.dart';
import '/data/entity/pairing_entity.dart';
import '/data/models/app_failure.dart';
import '/data/models/app_response.dart';
import '/data/repos/status_repository.dart';

typedef PairFunction =
    Future<(MemoriesClient, PairResponse)> Function(
      QrPayload payload, {
      required String deviceName,
      required String platform,
    });

abstract class PairingRepository {
  /// The stored pairing, or null when this phone is not paired.
  PairingEntity? get current;

  /// Decodes the scanned QR text, pairs with the laptop and stores the result.
  Future<AppResponse<PairingEntity>> pairWithCode(String qrText);

  /// Remembers where the laptop answered last.
  Future<AppResponse<void>> updateAddress(String host, int port);

  Future<AppResponse<void>> unpair();
}

class ImpPairingRepository implements PairingRepository {
  ImpPairingRepository({
    required this._cache,
    required this._deviceName,
    required this._platform,
    this._pair = MemoriesClient.pair,
    this._status,
  });

  final CacheService _cache;
  final Future<String> Function() _deviceName;
  final String _platform;
  final PairFunction _pair;

  /// Cleared on pair and unpair, so the home screen never shows another pairing's coverage.
  final StatusRepository? _status;

  @override
  PairingEntity? get current {
    String? text(String key) {
      final value = _cache.getData(key: key);
      return value is String && value.isNotEmpty ? value : null;
    }

    final deviceId = text(kDeviceId);
    final token = text(kDeviceToken);
    final name = text(kLaptopName);
    final cert = text(kCertSha256);
    final host = text(kLaptopHost);
    final port = int.tryParse(text(kLaptopPort) ?? '');
    if (deviceId == null ||
        token == null ||
        name == null ||
        cert == null ||
        host == null ||
        port == null) {
      return null;
    }
    return PairingEntity(
      deviceId: deviceId,
      deviceToken: token,
      laptopName: name,
      certSha256: cert,
      host: host,
      port: port,
    );
  }

  @override
  Future<AppResponse<PairingEntity>> pairWithCode(String qrText) async {
    final QrPayload payload;
    try {
      payload = QrPayload.decode(qrText.trim());
    } on FormatException catch (error) {
      return AppResponse.fail(AppFailure(FailureKind.invalidQr, error.message));
    }
    try {
      final (client, paired) = await _pair(
        payload,
        deviceName: await _deviceName(),
        platform: _platform,
      );
      client.close();
      final entity = PairingEntity(
        deviceId: paired.deviceId,
        deviceToken: paired.deviceToken,
        laptopName: paired.laptopName,
        certSha256: payload.certSha256,
        host: payload.host,
        port: payload.port,
      );
      await _status?.clear();
      if (!await _save(entity)) {
        return const AppResponse.fail(
          AppFailure(FailureKind.unexpected, 'secure storage write failed'),
        );
      }
      return AppResponse.ok(entity);
    } on MemoriesException catch (error) {
      return AppResponse.fail(failureFor(error));
    } on Object catch (error) {
      return AppResponse.fail(AppFailure(FailureKind.unexpected, '$error'));
    }
  }

  @override
  Future<AppResponse<void>> updateAddress(String host, int port) async {
    try {
      await _cache.saveData(key: kLaptopHost, value: host);
      await _cache.saveData(key: kLaptopPort, value: '$port');
      return const AppResponse.ok(null);
    } on Object catch (error) {
      return AppResponse.fail(AppFailure(FailureKind.unexpected, '$error'));
    }
  }

  @override
  Future<AppResponse<void>> unpair() async {
    try {
      var removed = true;
      for (final key in const [
        kDeviceId,
        kDeviceToken,
        kLaptopName,
        kCertSha256,
        kLaptopHost,
        kLaptopPort,
      ]) {
        removed = await _cache.removeData(key: key) && removed;
      }
      await _status?.clear();
      if (!removed) {
        return const AppResponse.fail(
          AppFailure(FailureKind.unexpected, 'secure storage delete failed'),
        );
      }
      return const AppResponse.ok(null);
    } on Object catch (error) {
      return AppResponse.fail(AppFailure(FailureKind.unexpected, '$error'));
    }
  }

  Future<bool> _save(PairingEntity entity) async {
    final values = {
      kDeviceId: entity.deviceId,
      kDeviceToken: entity.deviceToken,
      kLaptopName: entity.laptopName,
      kCertSha256: entity.certSha256,
      kLaptopHost: entity.host,
      kLaptopPort: '${entity.port}',
    };
    var ok = true;
    for (final entry in values.entries) {
      ok = await _cache.saveData(key: entry.key, value: entry.value) && ok;
    }
    return ok;
  }
}

/// Engine exceptions as the failures screens act on (common brief: "map engine outcomes").
AppFailure failureFor(MemoriesException error) => switch (error) {
  CertificateMismatchException() => AppFailure(
    FailureKind.notYourLaptop,
    error.message,
  ),
  UnauthorizedException() => AppFailure(FailureKind.notPaired, error.message),
  PairingRejectedException() => AppFailure(
    FailureKind.pairingRejected,
    error.message,
  ),
  LaptopUnreachableException() => AppFailure(
    FailureKind.laptopNotFound,
    error.message,
  ),
  NotLocalNetworkException() => AppFailure(
    FailureKind.notLocalNetwork,
    error.message,
  ),
  MemoriesApiException(code: 'disk_full') => AppFailure(
    FailureKind.laptopDiskFull,
    error.message,
  ),
  _ => AppFailure(FailureKind.protocolError, error.message),
};
