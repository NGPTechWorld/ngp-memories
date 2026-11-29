import 'package:flutter_test/flutter_test.dart';
import 'package:phone_app/core/services/cache/cache_keys.dart';
import 'package:phone_app/core/services/discovery/laptop_discovery.dart';
import 'package:phone_app/data/models/app_failure.dart';
import 'package:phone_app/data/repos/laptop_repository.dart';
import 'package:phone_app/data/repos/pairing_repository.dart';

import '../../support/fakes.dart';

void main() {
  late TestLaptop laptop;
  late TestLaptop stranger;

  setUpAll(() async {
    laptop = await TestLaptop.start(name: 'Mohamad PC');
    stranger = await TestLaptop.start(name: 'Other PC');
  });
  tearDownAll(() async {
    await laptop.close();
    await stranger.close();
  });

  late MemoryCacheService cache;
  late ImpPairingRepository pairing;
  late FakeDiscovery discovery;
  late ImpLaptopRepository repo;

  setUp(() async {
    cache = MemoryCacheService();
    pairing = ImpPairingRepository(
      cache: cache,
      deviceName: () async => 'Phone',
      platform: 'android',
    );
    expect(
      (await pairing.pairWithCode(laptop.payload().encode())).success,
      isTrue,
    );
    discovery = FakeDiscovery();
    repo = ImpLaptopRepository(pairing: pairing, discovery: discovery);
  });

  DiscoveredLaptop advertised({String? cert, String name = 'Mohamad PC'}) =>
      DiscoveredLaptop(
        name: name,
        host: '127.0.0.1',
        port: laptop.server.port,
        certSha256: cert ?? laptop.server.certificateSha256,
      );

  test('reaches the laptop at the last known address without mDNS', () async {
    final result = await repo.connect();
    expect(result.success, isTrue, reason: '${result.failure}');
    expect(result.data!.ping.laptopName, 'Mohamad PC');
    expect(discovery.calls, 0);
    result.data!.client.close();
  });

  test('falls back to mDNS when the last address is dead', () async {
    await pairing.updateAddress('127.0.0.1', 1);
    discovery.laptops = [
      advertised(cert: 'f' * 64, name: 'Someone else'),
      advertised(),
    ];
    final result = await repo.connect();
    expect(result.success, isTrue, reason: '${result.failure}');
    expect(discovery.calls, 1);
    // The new address is remembered.
    expect(pairing.current!.port, laptop.server.port);
    result.data!.client.close();
  });

  test(
    'a name-only match with another certificate is ignored, no re-pair',
    () async {
      await pairing.updateAddress('127.0.0.1', 1);
      discovery.laptops = [
        DiscoveredLaptop(
          name: 'Mohamad PC',
          host: '127.0.0.1',
          port: stranger.server.port,
          certSha256: stranger.server.certificateSha256,
        ),
      ];
      final result = await repo.connect();
      expect(result.failure!.kind, FailureKind.laptopNotFound);
    },
  );

  test(
    'without a cert TXT the name is used, and a refusal is only not found',
    () async {
      await pairing.updateAddress('127.0.0.1', 1);
      discovery.laptops = [
        DiscoveredLaptop(
          name: 'Mohamad PC',
          host: '127.0.0.1',
          port: stranger.server.port,
        ),
      ];
      final result = await repo.connect();
      expect(result.failure!.kind, FailureKind.laptopNotFound);
      expect(result.failure!.needsPairing, isFalse);

      discovery.laptops = [
        DiscoveredLaptop(
          name: 'Mohamad PC',
          host: '127.0.0.1',
          port: laptop.server.port,
        ),
      ];
      final found = await repo.connect();
      expect(found.success, isTrue);
      found.data!.client.close();
    },
  );

  test('not found when neither the address nor mDNS answers', () async {
    await pairing.updateAddress('127.0.0.1', 1);
    final result = await repo.connect();
    expect(result.failure!.kind, FailureKind.laptopNotFound);
  });

  test(
    'another certificate at the address and no match: not your laptop',
    () async {
      await pairing.updateAddress('127.0.0.1', stranger.server.port);
      final result = await repo.connect();
      expect(result.failure!.kind, FailureKind.notYourLaptop);
      expect(result.failure!.needsPairing, isTrue);
    },
  );

  test('a laptop that forgot the token asks to pair again', () async {
    await cache.saveData(key: kDeviceToken, value: 'unknown-token');
    final result = await repo.connect();
    expect(result.failure!.kind, FailureKind.notPaired);
  });

  test('no pairing at all', () async {
    await pairing.unpair();
    final result = await repo.connect();
    expect(result.failure!.kind, FailureKind.notPaired);
  });
}
