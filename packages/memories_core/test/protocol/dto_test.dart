import 'package:memories_core/memories_core.dart';
import 'package:test/test.dart';

void main() {
  final item = MediaItem(
    localId: 'x',
    sha256: 'b' * 64,
    size: 5,
    type: MediaType.photo,
    takenAt: DateTime.utc(2026, 11, 26),
    originalFilename: 'IMG.jpg',
    albums: const ['Trip'],
  );

  test('BlobStatus uses snake_case', () {
    const status = BlobStatus(
      state: BlobState.receiving,
      receivedBytes: 3,
      size: 5,
    );
    expect(status.toMap(), {
      'state': 'receiving',
      'received_bytes': 3,
      'size': 5,
    });
    final back = BlobStatus.fromMap(status.toMap());
    expect(back.state, BlobState.receiving);
    expect(back.receivedBytes, 3);
  });

  test('InventoryResponse maps hashes to states', () {
    final response = InventoryResponse.fromMap({
      'states': {'b' * 64: 'verified', 'c' * 64: 'missing'},
    });
    expect(response.states['b' * 64], BlobState.verified);
    expect(response.states['c' * 64], BlobState.missing);
    expect(response.toMap()['states'], {
      'b' * 64: 'verified',
      'c' * 64: 'missing',
    });
  });

  test('LibraryResponse carries the device id next to each item', () {
    final library = LibraryResponse(
      devices: const [
        DeviceInfo(deviceId: 'd1', deviceName: 'Phone A', platform: 'android'),
      ],
      items: [LibraryItem(deviceId: 'd1', item: item)],
    );
    final map = library.toMap();
    expect((map['items']! as List).single, containsPair('device_id', 'd1'));
    final back = LibraryResponse.fromMap(map);
    expect(back.items.single.item, item);
    expect(back.devices.single.deviceName, 'Phone A');
  });

  test('LibraryItem carries an optional last_seen_at', () {
    final seen = LibraryItem(
      deviceId: 'd1',
      item: item,
      lastSeenAt: DateTime.utc(2026, 11, 28, 9, 30),
    );
    expect(seen.toMap()['last_seen_at'], '2026-11-28T09:30:00.000Z');
    expect(
      LibraryItem.fromMap(seen.toMap()).lastSeenAt,
      DateTime.utc(2026, 11, 28, 9, 30),
    );
    // Absent means unknown, and older servers never send it.
    final unknown = LibraryItem(deviceId: 'd1', item: item);
    expect(unknown.toMap().containsKey('last_seen_at'), isFalse);
    expect(LibraryItem.fromMap(unknown.toMap()).lastSeenAt, isNull);
    // A time with an offset is read as UTC.
    final offset = LibraryItem.fromMap({
      ...unknown.toMap(),
      'last_seen_at': '2026-11-28T12:30:00+03:00',
    });
    expect(offset.lastSeenAt, DateTime.utc(2026, 11, 28, 9, 30));
    expect(offset.lastSeenAt!.isUtc, isTrue);
  });

  test('pairing and errors', () {
    const request = PairRequest(
      pairingToken: 't',
      deviceName: 'Phone A',
      platform: 'ios',
    );
    expect(request.toMap(), {
      'pairing_token': 't',
      'device_name': 'Phone A',
      'platform': 'ios',
    });
    expect(PairRequest.fromMap(request.toMap()).deviceName, 'Phone A');

    const response = PairResponse(
      deviceId: 'd1',
      deviceToken: 'secret',
      laptopName: 'L',
    );
    expect(PairResponse.fromMap(response.toMap()).deviceToken, 'secret');

    const error = ApiError(
      code: 'disk_full',
      message: 'The laptop disk is full.',
    );
    expect(ApiError.fromMap(error.toMap()).code, 'disk_full');
  });

  test('PingResponse uses snake_case and round-trips', () {
    const ping = PingResponse(laptopName: 'Laptop', libraryReady: true);
    expect(ping.toMap(), {'laptop_name': 'Laptop', 'library_ready': true});
    final back = PingResponse.fromMap(ping.toMap());
    expect(back.laptopName, 'Laptop');
    expect(back.libraryReady, isTrue);
  });

  group('InventoryRequest', () {
    test('permission_limited is omitted when unknown (old phones)', () {
      final request = InventoryRequest(items: [item]);
      expect(request.toMap().containsKey('permission_limited'), isFalse);
      final back = InventoryRequest.fromMap(request.toMap());
      expect(back.items, [item]);
      expect(back.permissionLimited, isNull);
    });

    test('permission_limited round-trips both ways', () {
      for (final value in [true, false]) {
        final map = InventoryRequest(
          items: [item],
          permissionLimited: value,
        ).toMap();
        expect(map['permission_limited'], value);
        expect(InventoryRequest.fromMap(map).permissionLimited, value);
      }
    });

    test('a non-bool permission_limited is rejected', () {
      expect(
        () => InventoryRequest.fromMap({
          'items': <Object?>[],
          'permission_limited': 'yes',
        }),
        throwsA(isA<TypeError>()),
      );
    });
  });
}
