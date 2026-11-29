import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:memories_core/memories_core.dart';
import 'package:phone_app/core/services/cache/cache_keys.dart';
import 'package:phone_app/core/utils/string_manager.dart';
import 'package:phone_app/data/entity/backup_status_entity.dart';
import 'package:phone_app/data/enums/attempt_result.dart';
import 'package:phone_app/data/models/app_failure.dart';
import 'package:phone_app/data/repos/pairing_repository.dart';
import 'package:phone_app/data/repos/status_repository.dart';

import '../../support/fakes.dart';

void main() {
  late TestLaptop laptop;
  late MemoryCacheService cache;
  late ImpPairingRepository repo;

  setUpAll(() async => laptop = await TestLaptop.start(name: 'Mohamad PC'));
  tearDownAll(() => laptop.close());

  setUp(() {
    cache = MemoryCacheService();
    repo = ImpPairingRepository(
      cache: cache,
      deviceName: () async => 'Pixel 9',
      platform: 'android',
    );
  });

  test('not paired at first', () {
    expect(repo.current, isNull);
  });

  test('pairs from the QR text and stores everything in the cache', () async {
    final payload = laptop.payload();
    final result = await repo.pairWithCode(payload.encode());

    expect(result.success, isTrue, reason: '${result.failure}');
    final paired = repo.current!;
    expect(paired.laptopName, 'Mohamad PC');
    expect(paired.certSha256, laptop.server.certificateSha256);
    expect(paired.host, '127.0.0.1');
    expect(paired.port, laptop.server.port);
    expect(paired.deviceToken, isNotEmpty);
    expect(
      laptop.server.index.devices.map((d) => d.deviceName),
      contains('Pixel 9'),
    );
    expect(cache.values[kDeviceToken], paired.deviceToken);
  });

  test('a code that is not ours is invalidQr', () async {
    final result = await repo.pairWithCode('https://example.com');
    expect(result.failure!.kind, FailureKind.invalidQr);
    expect(repo.current, isNull);
  });

  test('a used pairing code is rejected', () async {
    final text = laptop.payload().encode();
    expect((await repo.pairWithCode(text)).success, isTrue);
    final again = await ImpPairingRepository(
      cache: MemoryCacheService(),
      deviceName: () async => 'Other',
      platform: 'ios',
    ).pairWithCode(text);
    expect(again.failure!.kind, FailureKind.pairingRejected);
  });

  test('a QR with another certificate is not your laptop', () async {
    final real = laptop.payload();
    final forged = QrPayload(
      host: real.host,
      port: real.port,
      certSha256: 'a' * 64,
      pairingToken: real.pairingToken,
      laptopName: real.laptopName,
    );
    final result = await repo.pairWithCode(forged.encode());
    expect(result.failure!.kind, FailureKind.notYourLaptop);
  });

  test('an unreachable laptop is laptopNotFound', () async {
    final real = laptop.payload();
    final gone = QrPayload(
      host: '127.0.0.1',
      port: 1,
      certSha256: real.certSha256,
      pairingToken: real.pairingToken,
      laptopName: real.laptopName,
    );
    final result = await repo.pairWithCode(gone.encode());
    expect(result.failure!.kind, FailureKind.laptopNotFound);
  });

  test('pair and unpair clear the previous coverage and attempts', () async {
    final dir = await Directory.systemTemp.createTemp('pair_status');
    addTearDown(() => dir.delete(recursive: true));
    final status = ImpStatusRepository(() async => dir);
    final withStatus = ImpPairingRepository(
      cache: MemoryCacheService(),
      deviceName: () async => 'Pixel 9',
      platform: 'android',
      status: status,
    );
    Future<void> seed() => status.recordAttempt(
      LastAttemptEntity(
        at: DateTime.utc(2026, 11, 1),
        result: AttemptResult.completed,
      ),
    );
    await seed();
    await withStatus.pairWithCode(laptop.payload().encode());
    expect((await status.read()).data!.lastAttempt, isNull);
    await seed();
    await withStatus.unpair();
    expect((await status.read()).data!.lastAttempt, isNull);
  });

  test('unpair reports a failed delete', () async {
    await repo.pairWithCode(laptop.payload().encode());
    cache.failRemoves = true;
    expect((await repo.unpair()).success, isFalse);
  });

  test('updateAddress and unpair', () async {
    await repo.pairWithCode(laptop.payload().encode());
    await repo.updateAddress('192.168.1.20', 4433);
    expect(repo.current!.host, '192.168.1.20');
    expect(repo.current!.port, 4433);
    await repo.unpair();
    expect(repo.current, isNull);
    expect(cache.values, isEmpty);
  });

  test('a laptop address outside the local network has its own message', () {
    final failure = failureFor(const NotLocalNetworkException());
    expect(failure.kind, FailureKind.notLocalNetwork);
    expect(failure.messageKey, StringManager.errorNotLocalNetwork);
    expect(failure.needsPairing, isFalse);
  });
}
