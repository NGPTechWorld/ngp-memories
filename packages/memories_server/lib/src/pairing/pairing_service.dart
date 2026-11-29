import 'dart:convert';
import 'dart:math';

import 'package:memories_core/memories_core.dart';

import '../index/library_index.dart';

class PairResult {
  const PairResult({required this.device, required this.deviceToken});

  final DeviceRecord device;
  final String deviceToken;
}

/// Issues one short-lived pairing token at a time (shown in the QR code) and
/// turns it into a long-lived device token.
class PairingService {
  PairingService(
    this._index, {
    DateTime Function()? now,
    Random? random,
    this.tokenLifetime = const Duration(minutes: 10),
  }) : _now = now ?? DateTime.now,
       _random = random ?? Random.secure();

  final LibraryIndex _index;
  final DateTime Function() _now;
  final Random _random;
  final Duration tokenLifetime;

  String? _pairingToken;
  DateTime? _pairingTokenExpiresAt;

  /// Returns a fresh pairing token; any previously issued one stops working.
  String issuePairingToken() {
    _pairingToken = _randomToken(24);
    _pairingTokenExpiresAt = _now().add(tokenLifetime);
    return _pairingToken!;
  }

  /// Null when the token is wrong, already used or expired.
  Future<PairResult?> pair(PairRequest request) async {
    final expiresAt = _pairingTokenExpiresAt;
    if (_pairingToken == null ||
        request.pairingToken != _pairingToken ||
        expiresAt == null ||
        _now().isAfter(expiresAt)) {
      return null;
    }
    _pairingToken = null;
    final deviceToken = _randomToken(32);
    final device = DeviceRecord(
      deviceId: _randomToken(12),
      deviceName: request.deviceName,
      platform: request.platform,
      tokenSha256: sha256OfBytes(utf8.encode(deviceToken)),
    );
    await _index.putDevice(device);
    return PairResult(device: device, deviceToken: deviceToken);
  }

  /// Expects `Bearer <token>`; returns the paired device or null.
  DeviceRecord? authenticate(String? authorizationHeader) {
    const prefix = 'Bearer ';
    if (authorizationHeader == null ||
        !authorizationHeader.startsWith(prefix)) {
      return null;
    }
    final token = authorizationHeader.substring(prefix.length).trim();
    if (token.isEmpty) return null;
    return _index.deviceByTokenSha256(sha256OfBytes(utf8.encode(token)));
  }

  String _randomToken(int bytes) => base64Url
      .encode(List<int>.generate(bytes, (_) => _random.nextInt(256)))
      .replaceAll('=', '');
}
