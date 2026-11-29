import 'dart:io';
import 'dart:typed_data';

import 'package:memories_core/memories_core.dart';
import 'package:memories_server/memories_server.dart';
import 'package:shelf/shelf.dart';
import 'package:shelf/shelf_io.dart' as shelf_io;
import 'package:test/test.dart';

void main() {
  late Directory temp;
  late MemoriesServer server;

  final bytes = Uint8List.fromList(List<int>.generate(1000, (i) => i % 251));
  final item = MediaItem(
    localId: 'x',
    sha256: sha256OfBytes(bytes),
    size: bytes.length,
    type: MediaType.photo,
    takenAt: DateTime.utc(2026, 11, 26),
    originalFilename: 'IMG.jpg',
  );

  setUpAll(() async {
    temp = await Directory.systemTemp.createTemp('client');
    server = await MemoriesServer.start(
      libraryRoot: Directory('${temp.path}/library'),
      configDir: Directory('${temp.path}/config'),
      laptopName: 'Laptop',
      address: InternetAddress.loopbackIPv4,
    );
  });
  tearDownAll(() async {
    await server.close();
    await temp.delete(recursive: true);
  });

  QrPayload qr() => server.pairingPayload(host: '127.0.0.1');

  test('pairs through the QR payload, uploads, lists and downloads', () async {
    final (client, paired) = await MemoriesClient.pair(
      qr(),
      deviceName: 'Phone A',
      platform: 'android',
    );
    addTearDown(client.close);
    expect(paired.laptopName, 'Laptop');
    final ping = await client.ping();
    expect(ping.laptopName, 'Laptop');
    expect(ping.libraryReady, isTrue);

    final inventory = await client.putInventory([item]);
    expect(inventory.states[item.sha256], BlobState.missing);

    final half = await client.uploadChunk(
      sha256: item.sha256,
      offset: 0,
      totalLength: bytes.length,
      bytes: bytes.sublist(0, 400),
    );
    expect(half.receivedBytes, 400);
    expect((await client.blobStatus(item.sha256)).receivedBytes, 400);

    final done = await client.uploadChunk(
      sha256: item.sha256,
      offset: 400,
      totalLength: bytes.length,
      bytes: bytes.sublist(400),
    );
    expect(done.state, BlobState.verified);

    expect((await client.library()).items.single.item, item);
    final tail = await (await client.downloadContent(
      item.sha256,
      fromByte: 900,
    )).expand((chunk) => chunk).toList();
    expect(tail, bytes.sublist(900));

    await expectLater(
      client.downloadContent(item.sha256, fromByte: bytes.length),
      throwsA(isA<MemoriesApiException>()),
    );
  });

  test(
    'wrong offset raises OffsetMismatchException with the real offset',
    () async {
      final (client, _) = await MemoriesClient.pair(
        qr(),
        deviceName: 'Phone B',
        platform: 'ios',
      );
      addTearDown(client.close);
      final other = Uint8List.fromList(List<int>.filled(50, 9));
      final otherItem = MediaItem(
        localId: 'y',
        sha256: sha256OfBytes(other),
        size: 50,
        type: MediaType.photo,
        takenAt: DateTime.utc(2026, 11, 26),
        originalFilename: 'B.jpg',
      );
      await client.putInventory([otherItem]);
      await client.uploadChunk(
        sha256: otherItem.sha256,
        offset: 0,
        totalLength: 50,
        bytes: other.sublist(0, 10),
      );
      await expectLater(
        client.uploadChunk(
          sha256: otherItem.sha256,
          offset: 5,
          totalLength: 50,
          bytes: other.sublist(5, 15),
        ),
        throwsA(
          isA<OffsetMismatchException>().having(
            (e) => e.receivedBytes,
            'receivedBytes',
            10,
          ),
        ),
      );
    },
  );

  test('a used pairing token is rejected', () async {
    final payload = qr();
    final (first, _) = await MemoriesClient.pair(
      payload,
      deviceName: 'C',
      platform: 'ios',
    );
    addTearDown(first.close);
    await expectLater(
      MemoriesClient.pair(payload, deviceName: 'D', platform: 'ios'),
      throwsA(isA<PairingRejectedException>()),
    );
  });

  test('a bad device token raises UnauthorizedException', () async {
    final payload = qr();
    final client = MemoriesClient(
      baseUri: payload.baseUri,
      certSha256: payload.certSha256,
      deviceToken: 'not-a-token',
    );
    addTearDown(client.close);
    await expectLater(client.ping(), throwsA(isA<UnauthorizedException>()));
  });

  test('a different certificate fingerprint is refused', () async {
    final payload = qr();
    final client = MemoriesClient(
      baseUri: payload.baseUri,
      certSha256: '0' * 64,
      deviceToken: 'x',
    );
    addTearDown(client.close);
    await expectLater(
      client.ping(),
      throwsA(isA<CertificateMismatchException>()),
    );
  });

  test('a public address is refused before anything is sent', () async {
    final client = MemoriesClient(
      baseUri: Uri.parse('https://8.8.8.8:47321'),
      certSha256: server.certificateSha256,
      deviceToken: 'x',
    );
    addTearDown(client.close);
    await expectLater(client.ping(), throwsA(isA<NotLocalNetworkException>()));
  });

  test('a name that resolves to a public address is refused', () async {
    final client = MemoriesClient(
      baseUri: Uri.parse('https://laptop.example:47321'),
      certSha256: server.certificateSha256,
      deviceToken: 'x',
      lookup: (host) async => [InternetAddress('93.184.216.34')],
    );
    addTearDown(client.close);
    await expectLater(client.ping(), throwsA(isA<NotLocalNetworkException>()));
  });

  test('a name that resolves to the local network is used', () async {
    final payload = qr();
    final client = MemoriesClient(
      baseUri: payload.baseUri.replace(host: 'localhost'),
      certSha256: payload.certSha256,
      deviceToken: 'not-a-token',
      lookup: (host) async => [InternetAddress.loopbackIPv4],
    );
    addTearDown(client.close);
    // Reaches the server (which then refuses the token): the local check let it through.
    await expectLater(client.ping(), throwsA(isA<UnauthorizedException>()));
  });

  test('a closed port raises LaptopUnreachableException', () async {
    final closed = await ServerSocket.bind(InternetAddress.loopbackIPv4, 0);
    final port = closed.port;
    await closed.close();
    final client = MemoriesClient(
      baseUri: Uri.parse('https://127.0.0.1:$port'),
      certSha256: server.certificateSha256,
      deviceToken: 'x',
    );
    addTearDown(client.close);
    await expectLater(
      client.ping(),
      throwsA(isA<LaptopUnreachableException>()),
    );
  });

  test('concurrent requests to a wrong certificate all report it', () async {
    final payload = qr();
    final client = MemoriesClient(
      baseUri: payload.baseUri,
      certSha256: '0' * 64,
      deviceToken: 'x',
    );
    addTearDown(client.close);
    final results = await Future.wait([
      for (var i = 0; i < 5; i++)
        Future<void>.delayed(
          Duration(milliseconds: i * 3),
          client.ping,
        ).then<Object?>((_) => null, onError: (Object e) => e),
    ]);
    expect(results, everyElement(isA<CertificateMismatchException>()));
  });

  test('a 404 download reports the not_found code', () async {
    final (client, _) = await MemoriesClient.pair(
      qr(),
      deviceName: 'E',
      platform: 'ios',
    );
    addTearDown(client.close);
    await expectLater(
      client.downloadContent('f' * 64),
      throwsA(
        isA<MemoriesApiException>()
            .having((e) => e.statusCode, 'statusCode', 404)
            .having((e) => e.code, 'code', 'not_found'),
      ),
    );
  });

  group('a laptop that answers with the wrong shape', () {
    late HttpServer garbage;
    late MemoriesClient client;

    setUp(() async {
      final bundle = await CertificateBundle.loadOrCreate(
        Directory('${temp.path}/garbage-config'),
        commonName: 'Garbage',
      );
      garbage = await shelf_io.serve(
        (_) => Response.ok(
          '{"unexpected": 1}',
          headers: {'content-type': 'application/json'},
        ),
        InternetAddress.loopbackIPv4,
        0,
        securityContext: bundle.toSecurityContext(),
      );
      client = MemoriesClient(
        baseUri: Uri.parse('https://127.0.0.1:${garbage.port}'),
        certSha256: bundle.sha256,
        deviceToken: 'x',
      );
    });
    tearDown(() async {
      client.close();
      await garbage.close(force: true);
    });

    final badResponse = throwsA(
      isA<MemoriesApiException>()
          .having((e) => e.statusCode, 'statusCode', 200)
          .having((e) => e.code, 'code', 'bad_response'),
    );

    test('ping', () => expectLater(client.ping(), badResponse));
    test(
      'inventory',
      () => expectLater(client.putInventory([item]), badResponse),
    );
    test(
      'blob status',
      () => expectLater(client.blobStatus(item.sha256), badResponse),
    );
    test('library', () => expectLater(client.library(), badResponse));
  });
}
