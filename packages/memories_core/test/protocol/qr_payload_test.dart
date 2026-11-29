import 'dart:convert';

import 'package:memories_core/memories_core.dart';
import 'package:test/test.dart';

void main() {
  final payload = QrPayload(
    host: '192.168.1.20',
    port: 47321,
    certSha256: 'c' * 64,
    pairingToken: 'token-123',
    laptopName: 'Laptop of Mohamad',
  );

  test('round-trips through the QR text', () {
    final decoded = QrPayload.decode(payload.encode());
    expect(decoded.host, '192.168.1.20');
    expect(decoded.port, 47321);
    expect(decoded.certSha256, 'c' * 64);
    expect(decoded.pairingToken, 'token-123');
    expect(decoded.laptopName, 'Laptop of Mohamad');
    expect(decoded.version, 1);
  });

  test('QR text is url-safe and starts with the scheme', () {
    final text = payload.encode();
    expect(text, startsWith('ngpmemories:'));
    expect(text, isNot(contains('+')));
    expect(text, isNot(contains('/')));
  });

  test('baseUri is https on host and port', () {
    expect(payload.baseUri, Uri.parse('https://192.168.1.20:47321'));
  });

  test('rejects other text and other versions', () {
    expect(
      () => QrPayload.decode('https://example.com'),
      throwsFormatException,
    );
    expect(
      () => QrPayload.decode('ngpmemories:eyJ2IjoyfQ'),
      throwsFormatException,
    );
  });

  test(
    'a v1 payload with missing or wrong-typed fields is a FormatException',
    () {
      String encode(String json) =>
          'ngpmemories:${base64Url.encode(utf8.encode(json)).replaceAll('=', '')}';
      expect(() => QrPayload.decode(encode('{"v":1}')), throwsFormatException);
      expect(
        () => QrPayload.decode(
          encode(
            '{"v":1,"host":"h","port":"443","cert_sha256":"c",'
            '"pairing_token":"t","laptop_name":"L"}',
          ),
        ),
        throwsFormatException,
      );
    },
  );

  group('only local hosts', () {
    String withHost(String host) => QrPayload(
      host: host,
      port: 47321,
      certSha256: 'c' * 64,
      pairingToken: 't',
      laptopName: 'L',
    ).encode();

    test('a public IP is refused', () {
      expect(
        () => QrPayload.decode(withHost('8.8.8.8')),
        throwsFormatException,
      );
    });

    test('an internet host name is refused', () {
      expect(
        () => QrPayload.decode(withHost('example.com')),
        throwsFormatException,
      );
    });

    test('a hotspot address is accepted', () {
      expect(
        QrPayload.decode(withHost('10.165.195.140')).host,
        '10.165.195.140',
      );
    });
  });
}
