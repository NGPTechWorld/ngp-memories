import 'dart:io';
import 'dart:math';

import 'package:memories_core/memories_core.dart';
import 'package:memories_server/memories_server.dart';
import 'package:test/test.dart';

void main() {
  late Directory root;
  late LibraryIndex index;
  late DateTime clock;
  late PairingService pairing;

  setUp(() async {
    root = await Directory.systemTemp.createTemp('pair');
    index = await LibraryIndex.open(LibraryLayout(root));
    clock = DateTime.utc(2026, 11, 28, 12);
    pairing = PairingService(index, now: () => clock, random: Random(1));
  });
  tearDown(() => root.delete(recursive: true));

  PairRequest request(String token) => PairRequest(
    pairingToken: token,
    deviceName: 'Phone A',
    platform: 'android',
  );

  test('a fresh token pairs once and the device token authenticates', () async {
    final token = pairing.issuePairingToken();
    final result = await pairing.pair(request(token));
    expect(result, isNotNull);
    expect(result!.device.deviceName, 'Phone A');
    expect(index.devices, hasLength(1));
    expect(
      pairing.authenticate('Bearer ${result.deviceToken}')!.deviceId,
      result.device.deviceId,
    );
    expect(index.devices.single.tokenSha256, isNot(result.deviceToken));
  });

  test('a token cannot be used twice', () async {
    final token = pairing.issuePairingToken();
    expect(await pairing.pair(request(token)), isNotNull);
    expect(await pairing.pair(request(token)), isNull);
  });

  test('a token expires after ten minutes', () async {
    final token = pairing.issuePairingToken();
    clock = clock.add(const Duration(minutes: 10, seconds: 1));
    expect(await pairing.pair(request(token)), isNull);
  });

  test('issuing a new token invalidates the old one', () async {
    final old = pairing.issuePairingToken();
    pairing.issuePairingToken();
    expect(await pairing.pair(request(old)), isNull);
  });

  test('wrong or missing bearer tokens do not authenticate', () async {
    expect(pairing.authenticate(null), isNull);
    expect(pairing.authenticate('Bearer nope'), isNull);
    expect(pairing.authenticate('Basic abc'), isNull);
  });
}
