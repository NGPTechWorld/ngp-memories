import 'dart:convert';

import '../util/local_network.dart';

/// What the laptop shows as a QR code for a phone to pair.
class QrPayload {
  const QrPayload({
    this.version = 1,
    required this.host,
    required this.port,
    required this.certSha256,
    required this.pairingToken,
    required this.laptopName,
  });

  static const String scheme = 'ngpmemories:';

  final int version;
  final String host;
  final int port;
  final String certSha256;
  final String pairingToken;
  final String laptopName;

  Uri get baseUri => Uri(scheme: 'https', host: host, port: port);

  String encode() {
    final json = jsonEncode({
      'v': version,
      'host': host,
      'port': port,
      'cert_sha256': certSha256,
      'pairing_token': pairingToken,
      'laptop_name': laptopName,
    });
    return '$scheme${base64Url.encode(utf8.encode(json)).replaceAll('=', '')}';
  }

  static QrPayload decode(String text) {
    if (!text.startsWith(scheme)) {
      throw const FormatException('Not an NGP Memories pairing code');
    }
    final Map<String, Object?> map;
    try {
      final body = base64Url.normalize(text.substring(scheme.length));
      map =
          jsonDecode(utf8.decode(base64Url.decode(body)))
              as Map<String, Object?>;
    } on Object {
      throw const FormatException('Damaged NGP Memories pairing code');
    }
    if (map['v'] != 1) {
      throw FormatException('Unsupported pairing code version: ${map['v']}');
    }
    final QrPayload payload;
    try {
      payload = QrPayload(
        host: map['host']! as String,
        port: map['port']! as int,
        certSha256: map['cert_sha256']! as String,
        pairingToken: map['pairing_token']! as String,
        laptopName: map['laptop_name']! as String,
      );
    } on TypeError {
      // A missing (`!` on null) or wrong-typed field.
      throw const FormatException('Incomplete NGP Memories pairing code');
    }
    // The app only pairs with a computer on the same network.
    if (!isLocalNetworkHost(payload.host)) {
      throw const FormatException(
        'The pairing code points outside your network',
      );
    }
    return payload;
  }
}
