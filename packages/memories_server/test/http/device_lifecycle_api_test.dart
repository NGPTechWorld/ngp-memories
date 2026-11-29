import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:memories_core/memories_core.dart';
import 'package:memories_server/memories_server.dart';
import 'package:shelf/shelf.dart';
import 'package:test/test.dart';

/// Removing a device and tracking when it was last seen, through the HTTP API.
void main() {
  late Directory root;
  late LibraryLayout layout;
  late LibraryIndex index;
  late PairingService pairing;
  late MemoriesApi api;
  late String auth;
  late String deviceId;
  var clock = DateTime.utc(2026, 11, 28, 10);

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
  }) => Future.value(
    api.handler(
      Request(
        method,
        Uri.parse('http://localhost$path'),
        headers: {'authorization': auth, ...headers},
        body: json != null ? jsonEncode(json) : body,
      ),
    ),
  );

  Future<Map<String, Object?>> jsonOf(Response response) async =>
      jsonDecode(await response.readAsString()) as Map<String, Object?>;

  setUp(() async {
    root = await Directory.systemTemp.createTemp('lifecycle_api');
    layout = LibraryLayout(root);
    index = await LibraryIndex.open(layout);
    pairing = PairingService(index);
    api = MemoriesApi(
      layout: layout,
      index: index,
      pairing: pairing,
      laptopName: 'Laptop',
      now: () => clock,
    );
    final response = await api.handler(
      Request(
        'POST',
        Uri.parse('http://localhost/v1/pair'),
        body: jsonEncode(
          PairRequest(
            pairingToken: pairing.issuePairingToken(),
            deviceName: 'Phone A',
            platform: 'android',
          ).toMap(),
        ),
      ),
    );
    final paired = PairResponse.fromMap(await jsonOf(response));
    auth = 'Bearer ${paired.deviceToken}';
    deviceId = paired.deviceId;
  });
  tearDown(() async {
    await api.close();
    await root.delete(recursive: true);
  });

  test(
    'after removal the token is 401, the library still lists the items',
    () async {
      await call(
        'PUT',
        '/v1/inventory',
        json: {
          'items': [item.toMap()],
        },
      );
      final upload = await call(
        'PATCH',
        '/v1/blobs/$sha',
        body: bytes,
        headers: {'upload-offset': '0', 'upload-length': '${bytes.length}'},
      );
      expect((await jsonOf(upload))['state'], 'verified');

      expect(await index.removeDevice(deviceId), isTrue);
      expect((await call('GET', '/v1/ping')).statusCode, 401);
      expect((await call('GET', '/v1/library')).statusCode, 401);

      // A second phone restores: the removed phone's items are still offered.
      final second = await api.handler(
        Request(
          'POST',
          Uri.parse('http://localhost/v1/pair'),
          body: jsonEncode(
            PairRequest(
              pairingToken: pairing.issuePairingToken(),
              deviceName: 'Phone B',
              platform: 'ios',
            ).toMap(),
          ),
        ),
      );
      auth = 'Bearer ${PairResponse.fromMap(await jsonOf(second)).deviceToken}';
      final library = LibraryResponse.fromMap(
        await jsonOf(await call('GET', '/v1/library')),
      );
      expect(
        library.devices.map((d) => d.deviceName),
        containsAll(['Phone A', 'Phone B']),
      );
      expect(library.items.single.deviceId, deviceId);
      expect(library.items.single.item.sha256, sha);
      expect(
        File('${root.path}/Phone A/2026/11/IMG_1.jpg').existsSync(),
        isTrue,
      );
    },
  );

  test(
    'authenticated requests record lastSeenAt; inventory persists it',
    () async {
      clock = DateTime.utc(2026, 11, 28, 11);
      await call('GET', '/v1/ping');
      expect(index.deviceById(deviceId)!.lastSeenAt, clock);
      expect(
        (await LibraryIndex.open(layout)).deviceById(deviceId)!.lastSeenAt,
        isNull,
      );

      clock = DateTime.utc(2026, 11, 28, 12);
      await call(
        'PUT',
        '/v1/inventory',
        json: {
          'items': [item.toMap()],
        },
      );
      expect(
        (await LibraryIndex.open(layout)).deviceById(deviceId)!.lastSeenAt,
        clock,
      );
    },
  );

  group('removal while a request is in flight', () {
    /// Sends [method] with a body the test feeds by hand.
    (Future<Response>, StreamController<List<int>>) streamed(
      String method,
      String path, {
      Map<String, String> headers = const {},
    }) {
      final body = StreamController<List<int>>();
      final response = Future.value(
        api.handler(
          Request(
            method,
            Uri.parse('http://localhost$path'),
            headers: {'authorization': auth, ...headers},
            body: body.stream,
          ),
        ),
      );
      return (response, body);
    }

    test(
      'an upload finished after removal is 401 and records nothing',
      () async {
        await call(
          'PUT',
          '/v1/inventory',
          json: {
            'items': [item.toMap()],
          },
        );
        final libraryBefore = index.libraryFor(deviceId);
        final (response, body) = streamed(
          'PATCH',
          '/v1/blobs/$sha',
          headers: {'upload-offset': '0', 'upload-length': '${bytes.length}'},
        );
        body.add(bytes.sublist(0, 4));
        await pumpEventQueue();
        expect(await index.removeDevice(deviceId), isTrue);
        body.add(bytes.sublist(4));
        await body.close();
        expect((await response).statusCode, 401);
        expect(index.blob(sha), isNull);
        expect(index.verifiedSha256, isEmpty);
        expect(index.libraryFor(deviceId), libraryBefore);
        expect(Directory('${root.path}/Phone A').existsSync(), isFalse);
      },
    );

    test(
      'an inventory finished after removal is 401 and changes nothing',
      () async {
        final (response, body) = streamed('PUT', '/v1/inventory');
        final json = utf8.encode(
          jsonEncode({
            'items': [item.toMap()],
          }),
        );
        body.add(json.sublist(0, 5));
        await pumpEventQueue();
        expect(await index.removeDevice(deviceId), isTrue);
        body.add(json.sublist(5));
        await body.close();
        expect((await response).statusCode, 401);
        expect(index.itemsFor(deviceId), isEmpty);
        expect(index.libraryFor(deviceId), isEmpty);
        final reopened = await LibraryIndex.open(layout);
        expect(reopened.itemsFor(deviceId), isEmpty);
      },
    );
  });

  group('inventory metadata', () {
    test(
      'permission_limited and the time are stored with the inventory',
      () async {
        clock = DateTime.utc(2026, 11, 28, 13);
        await call(
          'PUT',
          '/v1/inventory',
          json: {
            'items': [item.toMap()],
            'permission_limited': true,
          },
        );
        for (final view in [index, await LibraryIndex.open(layout)]) {
          final device = view.deviceById(deviceId)!;
          expect(device.permissionLimited, isTrue);
          expect(device.lastInventoryAt, clock);
        }

        clock = DateTime.utc(2026, 11, 28, 14);
        await call('PUT', '/v1/inventory', json: {'items': <Object?>[]});
        final device = (await LibraryIndex.open(layout)).deviceById(deviceId)!;
        expect(
          device.permissionLimited,
          isNull,
          reason: 'absent means unknown',
        );
        expect(device.lastInventoryAt, clock, reason: 'an empty list counts');
      },
    );

    test('a paired device that never sent an inventory has none', () {
      expect(index.deviceById(deviceId)!.lastInventoryAt, isNull);
    });

    test('a non-bool permission_limited is 400', () async {
      final response = await call(
        'PUT',
        '/v1/inventory',
        json: {'items': <Object?>[], 'permission_limited': 'yes'},
      );
      expect(response.statusCode, 400);
      expect(index.deviceById(deviceId)!.lastInventoryAt, isNull);
    });
  });

  group('pair body cap', () {
    Future<Response> pair(List<int> body) => Future.value(
      api.handler(
        Request(
          'POST',
          Uri.parse('http://localhost/v1/pair'),
          body: Stream.value(body),
        ),
      ),
    );

    test('a pair body over 4 KiB is 413, a normal one is not', () async {
      final big = utf8.encode(
        jsonEncode({
          'pairing_token': pairing.issuePairingToken(),
          'device_name': 'x' * 5000,
          'platform': 'android',
        }),
      );
      final response = await pair(big);
      expect(response.statusCode, 413);
      final ok = utf8.encode(
        jsonEncode(
          PairRequest(
            pairingToken: pairing.issuePairingToken(),
            deviceName: 'Phone B',
            platform: 'ios',
          ).toMap(),
        ),
      );
      expect((await pair(ok)).statusCode, 200);
    });
  });

  test('removing a device emits a removed event', () async {
    final events = <ServerEvent>[];
    final sub = api.events.listen(events.add);
    addTearDown(sub.cancel);
    api.emitRemoved(deviceId);
    await pumpEventQueue();
    expect(events.single.type, ServerEventType.removed);
    expect(events.single.deviceId, deviceId);
  });
}
