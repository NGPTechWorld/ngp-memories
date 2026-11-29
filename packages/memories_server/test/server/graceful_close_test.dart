import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:memories_core/memories_core.dart';
import 'package:memories_server/memories_server.dart';
import 'package:test/test.dart';

/// A restart on the same library must not leave the old server writing the index after the new
/// one opened it: close() waits for in-flight requests and for the index to be idle.
void main() {
  late Directory temp;
  late Directory library;
  late Directory config;

  final bytes = Uint8List.fromList(List<int>.generate(2000, (i) => i % 251));
  final item = MediaItem(
    localId: 'x',
    sha256: sha256OfBytes(bytes),
    size: bytes.length,
    type: MediaType.photo,
    takenAt: DateTime.utc(2026, 11, 26),
    originalFilename: 'IMG.jpg',
  );

  setUp(() async {
    temp = await Directory.systemTemp.createTemp('close');
    library = Directory('${temp.path}/library');
    config = Directory('${temp.path}/config');
  });
  tearDown(() => temp.delete(recursive: true));

  Future<MemoriesServer> start() => MemoriesServer.start(
    libraryRoot: library,
    configDir: config,
    laptopName: 'Laptop',
    address: InternetAddress.loopbackIPv4,
  );

  test(
    'close during the final chunk waits for it; the blob is recorded',
    () async {
      final server = await start();
      final (client, paired) = await MemoriesClient.pair(
        server.pairingPayload(host: '127.0.0.1'),
        deviceName: 'Phone A',
        platform: 'android',
      );
      await client.putInventory([item]);
      client.close();

      final http = HttpClient()..badCertificateCallback = (_, _, _) => true;
      addTearDown(() => http.close(force: true));
      final request = await http.patchUrl(
        Uri.parse('https://127.0.0.1:${server.port}/v1/blobs/${item.sha256}'),
      );
      request.headers
        ..set('authorization', 'Bearer ${paired.deviceToken}')
        ..set('upload-offset', '0')
        ..set('upload-length', '${bytes.length}')
        ..contentLength = bytes.length;
      request.add(bytes.sublist(0, 1000));
      await request.flush();
      // Let the server start reading the body.
      await Future<void>.delayed(const Duration(milliseconds: 300));

      var closed = false;
      final closing = server.close().then((_) => closed = true);
      await Future<void>.delayed(const Duration(milliseconds: 300));
      expect(closed, isFalse, reason: 'an upload is still in flight');

      request.add(bytes.sublist(1000));
      final response = await request.close();
      final body = jsonDecode(await utf8.decodeStream(response)) as Map;
      expect(response.statusCode, 200);
      expect(body['state'], 'verified');
      await closing;

      final reopened = await LibraryIndex.open(LibraryLayout(library));
      expect(reopened.blob(item.sha256)!.state, BlobState.verified);
    },
    timeout: const Timeout(Duration(minutes: 2)),
  );

  test(
    'close gives up on a stuck request after the drain timeout',
    () async {
      final server = await start();
      final (client, paired) = await MemoriesClient.pair(
        server.pairingPayload(host: '127.0.0.1'),
        deviceName: 'Phone A',
        platform: 'android',
      );
      await client.putInventory([item]);
      client.close();
      final http = HttpClient()..badCertificateCallback = (_, _, _) => true;
      addTearDown(() => http.close(force: true));
      final request = await http.patchUrl(
        Uri.parse('https://127.0.0.1:${server.port}/v1/blobs/${item.sha256}'),
      );
      request.headers
        ..set('authorization', 'Bearer ${paired.deviceToken}')
        ..set('upload-offset', '0')
        ..set('upload-length', '${bytes.length}')
        ..contentLength = bytes.length;
      request.add(bytes.sublist(0, 10));
      await request.flush();
      await Future<void>.delayed(const Duration(milliseconds: 300));
      final watch = Stopwatch()..start();
      await server.close(drainTimeout: const Duration(milliseconds: 500));
      expect(watch.elapsed, lessThan(const Duration(seconds: 10)));
      // The stuck upload ended with the connection cut, so its partial file is closed.
      await File('${library.path}/.ngp/partial/${item.sha256}.part').delete();
      unawaited(request.close().then((_) {}, onError: (Object _) {}));
    },
    timeout: const Timeout(Duration(minutes: 2)),
  );
}
