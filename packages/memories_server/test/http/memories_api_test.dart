import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:memories_core/memories_core.dart';
import 'package:memories_server/memories_server.dart';
import 'package:memories_server/src/http/error_middleware.dart';
import 'package:shelf/shelf.dart';
import 'package:test/test.dart';

void main() {
  late Directory root;
  late LibraryLayout layout;
  late LibraryIndex index;
  late PairingService pairing;
  late MemoriesApi api;
  late String auth;

  final bytes = Uint8List.fromList(List<int>.generate(10, (i) => i));
  final sha = sha256OfBytes(bytes);
  final item = MediaItem(
    localId: 'x',
    sha256: sha,
    size: bytes.length,
    type: MediaType.photo,
    takenAt: DateTime.utc(2026, 11, 26, 10),
    originalFilename: 'IMG_1.jpg',
    albums: const ['Wedding'],
  );

  Future<Response> call(
    String method,
    String path, {
    Object? json,
    List<int>? body,
    Map<String, String> headers = const {},
    bool withAuth = true,
  }) {
    return Future.value(
      api.handler(
        Request(
          method,
          Uri.parse('http://localhost$path'),
          headers: {
            if (withAuth) 'authorization': auth,
            if (json != null) 'content-type': 'application/json',
            ...headers,
          },
          body: json != null ? jsonEncode(json) : body,
        ),
      ),
    );
  }

  Future<Map<String, Object?>> jsonOf(Response response) async =>
      jsonDecode(await response.readAsString()) as Map<String, Object?>;

  Future<Response> patch(int offset, List<int> chunk) => call(
    'PATCH',
    '/v1/blobs/$sha',
    body: chunk,
    headers: {'upload-offset': '$offset', 'upload-length': '${bytes.length}'},
  );

  setUp(() async {
    root = await Directory.systemTemp.createTemp('api');
    layout = LibraryLayout(root);
    index = await LibraryIndex.open(layout);
    pairing = PairingService(index);
    api = MemoriesApi(
      layout: layout,
      index: index,
      pairing: pairing,
      laptopName: 'Laptop',
      toLocal: (utc) => utc.add(const Duration(hours: 3)),
    );
    final paired = await call(
      'POST',
      '/v1/pair',
      withAuth: false,
      json: PairRequest(
        pairingToken: pairing.issuePairingToken(),
        deviceName: 'Phone A',
        platform: 'android',
      ).toMap(),
    );
    expect(paired.statusCode, 200);
    auth = 'Bearer ${PairResponse.fromMap(await jsonOf(paired)).deviceToken}';
  });
  tearDown(() async {
    await api.close();
    await root.delete(recursive: true);
  });

  test('pair with a wrong token is 403', () async {
    final response = await call(
      'POST',
      '/v1/pair',
      withAuth: false,
      json: const PairRequest(
        pairingToken: 'bad',
        deviceName: 'B',
        platform: 'ios',
      ).toMap(),
    );
    expect(response.statusCode, 403);
    expect((await jsonOf(response))['code'], 'pairing_token_invalid');
  });

  test('routes need a device token', () async {
    final response = await call('GET', '/v1/ping', withAuth: false);
    expect(response.statusCode, 401);
    expect((await jsonOf(response))['code'], 'unauthorized');
  });

  test('ping answers with the laptop name', () async {
    expect(
      (await jsonOf(await call('GET', '/v1/ping')))['laptop_name'],
      'Laptop',
    );
  });

  test('upload in two chunks, verify, then download with a range', () async {
    final inventory = await call(
      'PUT',
      '/v1/inventory',
      json: {
        'items': [item.toMap()],
      },
    );
    expect(
      InventoryResponse.fromMap(await jsonOf(inventory)).states[sha],
      BlobState.missing,
    );

    final first = BlobStatus.fromMap(
      await jsonOf(await patch(0, bytes.sublist(0, 4))),
    );
    expect(first.state, BlobState.receiving);
    expect(first.receivedBytes, 4);

    final status = BlobStatus.fromMap(
      await jsonOf(await call('GET', '/v1/blobs/$sha')),
    );
    expect(status.receivedBytes, 4);

    final last = BlobStatus.fromMap(
      await jsonOf(await patch(4, bytes.sublist(4))),
    );
    expect(last.state, BlobState.verified);

    final stored = File('${root.path}/Phone A/2026/11/IMG_1.jpg');
    expect(await stored.readAsBytes(), bytes);
    expect(index.verifiedSha256, {sha});
    expect(await readJson(layout.albumsFile), {
      'Phone A': {
        'Wedding': ['Phone A/2026/11/IMG_1.jpg'],
      },
    });

    final ranged = await call(
      'GET',
      '/v1/blobs/$sha/content',
      headers: {'range': 'bytes=6-'},
    );
    expect(ranged.statusCode, 206);
    expect(ranged.headers['content-range'], 'bytes 6-9/10');
    expect(
      await ranged.read().expand((chunk) => chunk).toList(),
      bytes.sublist(6),
    );

    final library = LibraryResponse.fromMap(
      await jsonOf(await call('GET', '/v1/library')),
    );
    expect(library.items.single.item, item);
    expect(library.devices.single.deviceName, 'Phone A');
  });

  test('wrong offset is 409 with the real received bytes', () async {
    await call(
      'PUT',
      '/v1/inventory',
      json: {
        'items': [item.toMap()],
      },
    );
    await patch(0, bytes.sublist(0, 4));
    final response = await patch(2, bytes.sublist(2, 6));
    expect(response.statusCode, 409);
    final body = await jsonOf(response);
    expect(body['code'], 'offset_mismatch');
    expect(body['received_bytes'], 4);
  });

  test('a blob that is not in the inventory is refused', () async {
    final response = await patch(0, bytes);
    expect(response.statusCode, 400);
    expect((await jsonOf(response))['code'], 'not_in_inventory');
  });

  test(
    'a corrupt upload is marked corrupt and the partial is deleted',
    () async {
      await call(
        'PUT',
        '/v1/inventory',
        json: {
          'items': [item.toMap()],
        },
      );
      final wrong = List<int>.filled(bytes.length, 7);
      final result = BlobStatus.fromMap(await jsonOf(await patch(0, wrong)));
      expect(result.state, BlobState.corrupt);
      expect(result.receivedBytes, 0);
      expect(await layout.partialFile(sha).exists(), isFalse);
      expect(index.verifiedSha256, isEmpty);
      final status = BlobStatus.fromMap(
        await jsonOf(await call('GET', '/v1/blobs/$sha')),
      );
      expect(status.state, BlobState.corrupt);
    },
  );

  test('more bytes than upload-length is refused', () async {
    await call(
      'PUT',
      '/v1/inventory',
      json: {
        'items': [item.toMap()],
      },
    );
    final response = await patch(0, List<int>.filled(bytes.length + 1, 1));
    expect(response.statusCode, 400);
    expect((await jsonOf(response))['code'], 'too_large');
    final status = BlobStatus.fromMap(
      await jsonOf(await call('GET', '/v1/blobs/$sha')),
    );
    expect(status.receivedBytes, 0);
  });

  test('content of an unverified blob is 404', () async {
    final response = await call('GET', '/v1/blobs/$sha/content');
    expect(response.statusCode, 404);
  });

  test('events report the verification', () async {
    final events = <ServerEventType>[];
    api.events.listen((event) => events.add(event.type));
    await call(
      'PUT',
      '/v1/inventory',
      json: {
        'items': [item.toMap()],
      },
    );
    await patch(0, bytes);
    await Future<void>.delayed(Duration.zero);
    expect(
      events,
      containsAllInOrder([ServerEventType.inventory, ServerEventType.verified]),
    );
  });

  test('concurrent PATCHes for the same sha are serialised', () async {
    await call(
      'PUT',
      '/v1/inventory',
      json: {
        'items': [item.toMap()],
      },
    );
    final responses = await Future.wait([
      patch(0, bytes.sublist(0, 4)),
      patch(0, bytes.sublist(0, 4)),
    ]);
    final codes = responses.map((r) => r.statusCode).toList()..sort();
    expect(codes, [200, 409]);
    final ok = responses.firstWhere((r) => r.statusCode == 200);
    final conflict = responses.firstWhere((r) => r.statusCode == 409);
    expect(BlobStatus.fromMap(await jsonOf(ok)).receivedBytes, 4);
    final body = await jsonOf(conflict);
    expect(body['code'], 'offset_mismatch');
    expect(body['received_bytes'], 4);
    expect(await layout.partialFile(sha).length(), 4);
    final status = BlobStatus.fromMap(
      await jsonOf(await call('GET', '/v1/blobs/$sha')),
    );
    expect(status.receivedBytes, 4);
  });

  test('concurrent verifies pick distinct destinations', () async {
    final bytesB = Uint8List.fromList(List<int>.generate(10, (i) => i + 100));
    final shaB = sha256OfBytes(bytesB);
    final itemB = MediaItem(
      localId: 'y',
      sha256: shaB,
      size: bytesB.length,
      type: MediaType.photo,
      takenAt: DateTime.utc(2026, 11, 26, 11),
      originalFilename: 'IMG_1.jpg',
      albums: const [],
    );
    await call(
      'PUT',
      '/v1/inventory',
      json: {
        'items': [item.toMap(), itemB.toMap()],
      },
    );
    final responses = await Future.wait([
      patch(0, bytes),
      call(
        'PATCH',
        '/v1/blobs/$shaB',
        body: bytesB,
        headers: {'upload-offset': '0', 'upload-length': '${bytesB.length}'},
      ),
    ]);
    for (final response in responses) {
      expect(response.statusCode, 200);
      expect(
        BlobStatus.fromMap(await jsonOf(response)).state,
        BlobState.verified,
      );
    }
    expect(index.verifiedSha256, {sha, shaB});
    final first = File('${root.path}/Phone A/2026/11/IMG_1.jpg');
    final second = File('${root.path}/Phone A/2026/11/IMG_1 (2).jpg');
    final contents = {
      base64Encode(await first.readAsBytes()),
      base64Encode(await second.readAsBytes()),
    };
    expect(contents, {base64Encode(bytes), base64Encode(bytesB)});
  });

  test('malformed inventory body is 400 bad_request', () async {
    final response = await call(
      'PUT',
      '/v1/inventory',
      json: {'items': 'nope'},
    );
    expect(response.statusCode, 400);
    expect((await jsonOf(response))['code'], 'bad_request');
  });

  test('malformed pair body is 400 bad_request', () async {
    final response = await call(
      'POST',
      '/v1/pair',
      withAuth: false,
      body: utf8.encode('not json'),
    );
    expect(response.statusCode, 400);
    expect((await jsonOf(response))['code'], 'bad_request');
  });

  test('content of a verified blob deleted from disk is 404', () async {
    await call(
      'PUT',
      '/v1/inventory',
      json: {
        'items': [item.toMap()],
      },
    );
    await patch(0, bytes);
    await File('${root.path}/Phone A/2026/11/IMG_1.jpg').delete();
    final response = await call('GET', '/v1/blobs/$sha/content');
    expect(response.statusCode, 404);
  });

  test('bad_request does not echo the exception text', () async {
    final response = await call(
      'POST',
      '/v1/pair',
      withAuth: false,
      body: utf8.encode('not json'),
    );
    expect(
      (await jsonOf(response))['message'],
      'The request body is malformed.',
    );
  });

  test('index write failure after rename rolls back to receiving', () async {
    await call(
      'PUT',
      '/v1/inventory',
      json: {
        'items': [item.toMap()],
      },
    );
    await patch(0, bytes.sublist(0, 9));
    final blocker = Directory('${root.path}/.ngp/index/blobs.json.tmp');
    await blocker.create();
    final response = await patch(9, bytes.sublist(9));
    expect(response.statusCode, isNot(200));
    expect((await jsonOf(response))['code'], 'index_write_failed');
    expect(index.verifiedSha256, isEmpty);
    final status = BlobStatus.fromMap(
      await jsonOf(await call('GET', '/v1/blobs/$sha')),
    );
    expect(status.state, BlobState.receiving);
    expect(status.receivedBytes, bytes.length);
    expect(
      File('${root.path}/Phone A/2026/11/IMG_1.jpg').existsSync(),
      isFalse,
    );

    await blocker.delete();
    final retry = BlobStatus.fromMap(
      await jsonOf(await patch(bytes.length, const [])),
    );
    expect(retry.state, BlobState.verified);
    expect(
      await File('${root.path}/Phone A/2026/11/IMG_1.jpg').readAsBytes(),
      bytes,
    );
  });

  test('a stalled body times out, keeps bytes and frees the lock', () async {
    api = MemoriesApi(
      layout: layout,
      index: index,
      pairing: pairing,
      laptopName: 'Laptop',
      bodyIdleTimeout: const Duration(milliseconds: 100),
    );
    await call(
      'PUT',
      '/v1/inventory',
      json: {
        'items': [item.toMap()],
      },
    );
    final controller = StreamController<List<int>>();
    controller.add(bytes.sublist(0, 4));
    final stalled = Future.value(
      api.handler(
        Request(
          'PATCH',
          Uri.parse('http://localhost/v1/blobs/$sha'),
          headers: {
            'authorization': auth,
            'upload-offset': '0',
            'upload-length': '${bytes.length}',
          },
          body: controller.stream,
        ),
      ),
    );
    final response = await stalled.timeout(const Duration(seconds: 5));
    expect(response.statusCode, 400);
    expect((await jsonOf(response))['code'], 'body_interrupted');
    final status = BlobStatus.fromMap(
      await jsonOf(await call('GET', '/v1/blobs/$sha')),
    );
    expect(status.receivedBytes, 4);
    final rest = BlobStatus.fromMap(
      await jsonOf(
        await patch(4, bytes.sublist(4)).timeout(const Duration(seconds: 5)),
      ),
    );
    expect(rest.state, BlobState.verified);
    await controller.close();
  });

  test('library and albums.json keep items deleted from the phone', () async {
    final bytesB = Uint8List.fromList(List<int>.generate(10, (i) => i + 50));
    final itemB = MediaItem(
      localId: 'y',
      sha256: sha256OfBytes(bytesB),
      size: bytesB.length,
      type: MediaType.photo,
      takenAt: DateTime.utc(2026, 11, 26, 11),
      originalFilename: 'IMG_2.jpg',
      albums: const ['Wedding'],
    );
    await call(
      'PUT',
      '/v1/inventory',
      json: {
        'items': [item.toMap(), itemB.toMap()],
      },
    );
    await patch(0, bytes);
    await call(
      'PATCH',
      '/v1/blobs/${itemB.sha256}',
      body: bytesB,
      headers: {'upload-offset': '0', 'upload-length': '${bytesB.length}'},
    );
    // The user deletes `item` from the phone.
    await call(
      'PUT',
      '/v1/inventory',
      json: {
        'items': [itemB.toMap()],
      },
    );
    Future<Set<String>> librarySha() async => LibraryResponse.fromMap(
      await jsonOf(await call('GET', '/v1/library')),
    ).items.map((entry) => entry.item.sha256).toSet();
    expect(await librarySha(), {sha, itemB.sha256});
    final albums = await readJson(layout.albumsFile) as Map<String, Object?>;
    expect(
      (albums['Phone A']! as Map<String, Object?>)['Wedding'],
      unorderedEquals([
        'Phone A/2026/11/IMG_1.jpg',
        'Phone A/2026/11/IMG_2.jpg',
      ]),
    );

    await api.close();
    index = await LibraryIndex.open(layout);
    api = MemoriesApi(
      layout: layout,
      index: index,
      pairing: PairingService(index),
      laptopName: 'Laptop',
    );
    expect(await librarySha(), {sha, itemB.sha256});
  });

  test('library: newest per localId is last, with last_seen_at', () async {
    var clock = DateTime.utc(2026, 11, 1);
    await api.close();
    api = MemoriesApi(
      layout: layout,
      index: index,
      pairing: pairing,
      laptopName: 'Laptop',
      now: () => clock,
    );
    final bytesB = Uint8List.fromList(List<int>.generate(10, (i) => i + 50));
    // The same photo edited: same localId, a new hash.
    final edited = MediaItem(
      localId: item.localId,
      sha256: sha256OfBytes(bytesB),
      size: bytesB.length,
      type: MediaType.photo,
      takenAt: item.takenAt,
      originalFilename: 'IMG_1.jpg',
    );
    Future<void> inventory(MediaItem shown) => call(
      'PUT',
      '/v1/inventory',
      json: {
        'items': [shown.toMap()],
      },
    );
    await inventory(item);
    await patch(0, bytes);
    clock = DateTime.utc(2026, 11, 2);
    await inventory(edited);
    await call(
      'PATCH',
      '/v1/blobs/${edited.sha256}',
      body: bytesB,
      headers: {'upload-offset': '0', 'upload-length': '${bytesB.length}'},
    );
    clock = DateTime.utc(2026, 11, 3);
    // The user reverts the edit: the first version is the newest again.
    await inventory(item);

    final library = LibraryResponse.fromMap(
      await jsonOf(await call('GET', '/v1/library')),
    );
    expect(library.items.map((entry) => entry.item.sha256), [
      edited.sha256,
      sha,
    ]);
    expect(library.items.map((entry) => entry.lastSeenAt), [
      DateTime.utc(2026, 11, 2),
      DateTime.utc(2026, 11, 3),
    ]);
  });

  test('ping answers with a PingResponse', () async {
    final ping = PingResponse.fromMap(
      await jsonOf(await call('GET', '/v1/ping')),
    );
    expect(ping.laptopName, 'Laptop');
    expect(ping.libraryReady, isTrue);
  });

  test('an uncaught error is a JSON 500 internal_error', () async {
    final deviceId = index.devices.single.deviceId;
    await Directory(
      '${root.path}/.ngp/index/items/$deviceId.json.tmp',
    ).create(recursive: true);
    final response = await call(
      'PUT',
      '/v1/inventory',
      json: {
        'items': [item.toMap()],
      },
    );
    expect(response.statusCode, 500);
    expect(response.headers['content-type'], 'application/json');
    expect(await jsonOf(response), {
      'code': 'internal_error',
      'message': 'Something went wrong on the laptop.',
    });
  });

  group('error middleware', () {
    Future<Response> run(Object error) async {
      final handler = const Pipeline()
          .addMiddleware(errorMiddleware())
          .addHandler((_) => throw error);
      return handler(Request('GET', Uri.parse('http://localhost/x')));
    }

    for (final code in [28, 39, 112]) {
      test('disk full (os error $code) is 507 disk_full', () async {
        final response = await run(
          FileSystemException('write failed', 'x', OSError('full', code)),
        );
        expect(response.statusCode, 507);
        expect((await jsonOf(response))['code'], 'disk_full');
      });
    }

    test('any other error is 500 internal_error', () async {
      final response = await run(StateError('boom'));
      expect(response.statusCode, 500);
      expect((await jsonOf(response))['code'], 'internal_error');
    });
  });

  group('inventory validation', () {
    Future<Response> putOne(Map<String, Object?> changes) => call(
      'PUT',
      '/v1/inventory',
      json: {
        'items': [
          {...item.toMap(), ...changes},
        ],
      },
    );

    for (final entry in <String, Map<String, Object?>>{
      'an uppercase sha256': {'sha256': sha.toUpperCase()},
      'a short sha256': {'sha256': 'abc'},
      'a negative size': {'size': -1},
      'an empty filename': {'original_filename': ''},
    }.entries) {
      test('${entry.key} is 400 bad_request', () async {
        final response = await putOne(entry.value);
        expect(response.statusCode, 400);
        expect((await jsonOf(response))['code'], 'bad_request');
        expect(index.itemsFor(index.devices.single.deviceId), isEmpty);
      });
    }

    test('size 0 is accepted', () async {
      final response = await putOne({'size': 0});
      expect(response.statusCode, 200);
    });
  });

  group('JSON body cap', () {
    MemoriesApi capped(int maxBytes) => MemoriesApi(
      layout: layout,
      index: index,
      pairing: pairing,
      laptopName: 'Laptop',
      maxJsonBodyBytes: maxBytes,
    );

    test('an inventory over the cap is 413 too_large', () async {
      await api.close();
      api = capped(100);
      final response = await call(
        'PUT',
        '/v1/inventory',
        json: {
          'items': [item.toMap(), item.toMap()],
        },
      );
      expect(response.statusCode, 413);
      expect((await jsonOf(response))['code'], 'too_large');
    });

    test('a streamed pair body over the cap is 413 too_large', () async {
      await api.close();
      api = capped(10);
      final response = await api.handler(
        Request(
          'POST',
          Uri.parse('http://localhost/v1/pair'),
          // A stream has no content-length: the cap must hold while reading.
          body: Stream.value(utf8.encode('{"pairing_token": "xxxxxxxx"}')),
        ),
      );
      expect(response.statusCode, 413);
      expect((await jsonOf(response))['code'], 'too_large');
    });

    test('the default cap is 32 MiB', () async {
      final response = await call(
        'PUT',
        '/v1/inventory',
        headers: {'content-type': 'application/json'},
        body: Uint8List(32 * 1024 * 1024 + 1),
      );
      expect(response.statusCode, 413);
    });
  });
}
