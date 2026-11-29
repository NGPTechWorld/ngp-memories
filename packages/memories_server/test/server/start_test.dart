import 'dart:io';
import 'package:memories_core/memories_core.dart';

import 'package:memories_server/memories_server.dart';
import 'package:test/test.dart';

void main() {
  late Directory temp;
  setUp(() async => temp = await Directory.systemTemp.createTemp('start'));
  tearDown(() => temp.delete(recursive: true));

  Future<MemoriesServer> start(
    int port, {
    List<int> fallbackPorts = const [],
  }) => MemoriesServer.start(
    libraryRoot: Directory('${temp.path}/library'),
    configDir: Directory('${temp.path}/config'),
    laptopName: 'Laptop',
    address: InternetAddress.loopbackIPv4,
    port: port,
    fallbackPorts: fallbackPorts,
  );

  test('a taken port falls back in order, inside one start', () async {
    final taken = await ServerSocket.bind(InternetAddress.loopbackIPv4, 0);
    addTearDown(taken.close);
    final alsoTaken = await ServerSocket.bind(InternetAddress.loopbackIPv4, 0);
    addTearDown(alsoTaken.close);
    final server = await start(taken.port, fallbackPorts: [alsoTaken.port, 0]);
    addTearDown(server.close);
    expect(server.port, isNot(anyOf(taken.port, alsoTaken.port)));
  });

  test('without fallbacks a taken port still throws', () async {
    final taken = await ServerSocket.bind(InternetAddress.loopbackIPv4, 0);
    addTearDown(taken.close);
    await expectLater(start(taken.port), throwsA(isA<SocketException>()));
  });

  test(
    'the regenerated flag survives a port fallback',
    () async {
      final first = await start(0);
      await first.close();
      await File('${temp.path}/config/certificate.pem').writeAsString('junk');
      final taken = await ServerSocket.bind(InternetAddress.loopbackIPv4, 0);
      addTearDown(taken.close);
      final server = await start(taken.port, fallbackPorts: [0]);
      addTearDown(server.close);
      expect(server.certificateRegenerated, isTrue);
      expect(server.certificateSha256, isNot(first.certificateSha256));
    },
    timeout: const Timeout(Duration(minutes: 2)),
  );

  test(
    'MemoriesServer.removeDevice emits removed only when it removed',
    () async {
      final server = await start(0);
      addTearDown(server.close);
      final (client, paired) = await MemoriesClient.pair(
        server.pairingPayload(host: '127.0.0.1'),
        deviceName: 'Phone A',
        platform: 'android',
      );
      client.close();
      final events = <ServerEvent>[];
      final sub = server.events.listen(events.add);
      addTearDown(sub.cancel);
      expect(await server.removeDevice(paired.deviceId), isTrue);
      expect(await server.removeDevice(paired.deviceId), isFalse);
      await pumpEventQueue();
      expect(events.map((e) => (e.type, e.deviceId)), [
        (ServerEventType.removed, paired.deviceId),
      ]);
    },
  );
}
