import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:laptop_app/core/services/network/lan_address_picker.dart';
import 'package:laptop_app/core/services/server/service_advertiser.dart';
import 'package:laptop_app/core/services/settings/json_file_store.dart';
import 'package:laptop_app/data/entity/laptop_settings.dart';
import 'package:laptop_app/data/models/app_failure.dart';
import 'package:laptop_app/data/repos/server_repository.dart';
import 'package:memories_core/memories_core.dart';
import 'package:memories_server/memories_server.dart';

class FakeAdvertiser implements ServiceAdvertiser {
  final List<Map<String, Object?>> started = [];
  int stops = 0;
  bool fail = false;

  @override
  Future<void> start({
    required String name,
    required int port,
    required Map<String, String> attributes,
  }) async {
    if (fail) throw StateError('no mDNS');
    started.add({'name': name, 'port': port, 'attributes': attributes});
  }

  @override
  Future<void> stop() async => stops++;
}

void main() {
  // RSA key generation is slow; one certificate folder serves every test.
  late Directory certificateDir;
  late Directory library;
  late FakeAdvertiser advertiser;
  late ImpServerRepository repository;
  final now = DateTime.utc(2026, 11, 28, 12);

  setUpAll(() async {
    certificateDir = await Directory.systemTemp.createTemp('laptop_cert');
  });
  tearDownAll(() => certificateDir.delete(recursive: true));

  setUp(() async {
    library = await Directory.systemTemp.createTemp('laptop_lib');
    advertiser = FakeAdvertiser();
    repository = ImpServerRepository(
      certificateDir: certificateDir,
      advertiser: advertiser,
      state: JsonFileStore(File('${library.path}/server_state.json')),
      interfaces: () async => const [
        InterfaceInfo(name: 'Wi-Fi', ipv4: ['192.168.1.20']),
        InterfaceInfo(name: 'vEthernet (WSL)', ipv4: ['172.20.0.1']),
      ],
      now: () => now,
      bindAddress: InternetAddress.loopbackIPv4,
    );
  });
  tearDown(() async {
    await repository.stop();
    await library.delete(recursive: true);
  });

  LaptopSettings settings({int port = 0}) => LaptopSettings(
    libraryPath: library.path,
    laptopName: 'Mohamad laptop',
    port: port,
    languageCode: 'ar',
  );

  Future<int> freePort() async {
    final socket = await ServerSocket.bind(InternetAddress.loopbackIPv4, 0);
    final port = socket.port;
    await socket.close();
    return port;
  }

  /// Pairs like a phone would, through the QR payload on 127.0.0.1.
  Future<(MemoriesClient, PairResponse)> pairPhone() {
    final code = repository.createPairingCode('127.0.0.1').data!;
    return MemoriesClient.pair(
      QrPayload.decode(code.payload),
      deviceName: 'Phone A',
      platform: 'android',
    );
  }

  test(
    'starts on the requested port, advertises name and fingerprint',
    () async {
      final port = await freePort();
      final result = await repository.start(settings(port: port));
      expect(result.success, isTrue);
      final status = result.data!;
      expect(status.port, port);
      expect(status.portFellBack, isFalse);
      expect(status.isAdvertising, isTrue);
      expect(advertiser.started.single, {
        'name': 'Mohamad laptop',
        'port': port,
        'attributes': {
          'name': 'Mohamad laptop',
          'cert_sha256': status.certificateSha256,
        },
      });

      final (client, paired) = await pairPhone();
      expect(paired.laptopName, 'Mohamad laptop');
      expect((await client.ping()).libraryReady, isTrue);
      client.close();
    },
    timeout: const Timeout(Duration(minutes: 2)),
  );

  test('a taken port falls back to a free one', () async {
    final taken = await ServerSocket.bind(InternetAddress.loopbackIPv4, 0);
    addTearDown(taken.close);
    final result = await repository.start(settings(port: taken.port));
    expect(result.success, isTrue);
    expect(result.data!.requestedPort, taken.port);
    expect(result.data!.port, isNot(taken.port));
    expect(result.data!.portFellBack, isTrue);
  });

  test('a corrupt index is a typed failure and the file stays', () async {
    final file = File('${library.path}/.ngp/index/devices.json');
    await file.parent.create(recursive: true);
    await file.writeAsString('{broken');
    final result = await repository.start(settings());
    expect(result.success, isFalse);
    expect(result.failure!.code, FailureCode.indexCorrupt);
    expect(
      File(result.failure!.detail!).absolute.path,
      file.absolute.path.replaceAll('/', Platform.pathSeparator),
    );
    expect(await file.readAsString(), '{broken');
    expect(repository.status, isNull);
  });

  test(
    'a locked certificate is certificateUnreadable and keeps the pair',
    () async {
      final first = (await repository.start(settings())).data!;
      await repository.stop();
      final key = File('${certificateDir.path}/private_key.pem');
      final handle = await key.open(mode: FileMode.append);
      await handle.lock(FileLock.exclusive);
      try {
        final result = await repository.start(settings());
        expect(result.failure!.code, FailureCode.certificateUnreadable);
      } finally {
        await handle.unlock();
        await handle.close();
      }
      final again = (await repository.start(settings())).data!;
      expect(again.certificateSha256, first.certificateSha256);
      expect(again.showCertificateNotice, isFalse);
    },
    skip: Platform.isWindows ? false : 'byte-range locks are advisory here',
  );

  test('mDNS failure keeps the server running', () async {
    advertiser.fail = true;
    final result = await repository.start(settings());
    expect(result.success, isTrue);
    expect(result.data!.isAdvertising, isFalse);
  });

  test('pairing code expires in 10 minutes and events are forwarded', () async {
    await repository.start(settings());
    final code = repository.createPairingCode('192.168.1.20').data!;
    expect(code.expiresAt, now.add(const Duration(minutes: 10)));
    expect(code.host, '192.168.1.20');
    expect(QrPayload.decode(code.payload).host, '192.168.1.20');

    final events = <ServerEvent>[];
    final sub = repository.events.listen(events.add);
    addTearDown(sub.cancel);
    final (client, paired) = await pairPhone();
    client.close();
    await pumpEventQueue();
    expect(events.single.type, ServerEventType.paired);
    expect(events.single.deviceId, paired.deviceId);
  });

  test('devices carry coverage; removal makes the token 401', () async {
    await repository.start(settings());
    final (client, paired) = await pairPhone();
    await client.putInventory([
      MediaItem(
        localId: 'a',
        sha256: 'a' * 64,
        size: 3,
        type: MediaType.video,
        takenAt: DateTime.utc(2026, 11, 20),
        originalFilename: 'a.mp4',
      ),
    ], permissionLimited: true);
    final device = repository.devices().data!.single;
    expect(device.deviceId, paired.deviceId);
    expect(device.deviceName, 'Phone A');
    expect(device.itemCount, 1);
    expect(device.lastSeenAt, isNotNull);
    expect(device.permissionLimited, isTrue);
    expect(device.lastInventoryAt, isNotNull);
    expect(device.hasInventory, isTrue);
    expect(device.coverage, isA<NoVerifiedBackup>());
    expect(device.coverage.remainingVideos, 1);

    expect((await repository.removeDevice(paired.deviceId)).data, isTrue);
    expect(repository.devices().data, isEmpty);
    await expectLater(client.ping(), throwsA(isA<UnauthorizedException>()));
    client.close();
  });

  test('a restart keeps the certificate, so phones stay paired', () async {
    final first = (await repository.start(settings())).data!;
    final (client, paired) = await pairPhone();
    final second = (await repository.start(settings())).data!;
    expect(second.certificateSha256, first.certificateSha256);
    expect(second.showCertificateNotice, isFalse);
    final again = MemoriesClient(
      baseUri: Uri(scheme: 'https', host: '127.0.0.1', port: second.port),
      certSha256: second.certificateSha256,
      deviceToken: paired.deviceToken,
    );
    expect((await again.ping()).laptopName, 'Mohamad laptop');
    again.close();
    client.close();
  });

  test('LAN addresses skip virtual adapters', () async {
    final addresses = (await repository.lanAddresses()).data!;
    expect(addresses.map((a) => a.address), ['192.168.1.20']);
  });

  test('calls before start fail with serverNotRunning', () {
    expect(
      repository.createPairingCode('h').failure!.code,
      FailureCode.serverNotRunning,
    );
    expect(repository.devices().failure!.code, FailureCode.serverNotRunning);
  });

  test('an unwritable library is libraryUnavailable', () async {
    // A file where the folder should be.
    final blocker = File('${library.path}/blocked');
    await blocker.writeAsString('x');
    final result = await repository.start(
      settings().copyWith(libraryPath: blocker.path),
    );
    expect(result.failure!.code, FailureCode.libraryUnavailable);
  });

  group('server state across restarts', () {
    test('the certificate notice survives a fallback and restarts until '
        'dismissed', () async {
      final first = (await repository.start(settings())).data!;
      await repository.stop();
      await File('${certificateDir.path}/certificate.pem').writeAsString('x');
      final taken = await ServerSocket.bind(InternetAddress.loopbackIPv4, 0);
      final fellBack = (await repository.start(
        settings(port: taken.port),
      )).data!;
      await taken.close();
      expect(fellBack.portFellBack, isTrue);
      expect(fellBack.showCertificateNotice, isTrue);
      expect(fellBack.certificateRegeneratedAt, now);
      expect(fellBack.certificateSha256, isNot(first.certificateSha256));

      final restarted = (await repository.start(settings())).data!;
      expect(restarted.showCertificateNotice, isTrue, reason: 'until seen');

      final changes = <bool>[];
      final sub = repository.statusChanges.listen(
        (s) => changes.add(s?.showCertificateNotice ?? false),
      );
      addTearDown(sub.cancel);
      await repository.dismissCertificateNotice();
      await pumpEventQueue();
      expect(repository.status!.showCertificateNotice, isFalse);
      expect(changes, [false]);
      expect(
        (await repository.start(settings())).data!.showCertificateNotice,
        isFalse,
      );
    }, timeout: const Timeout(Duration(minutes: 2)));

    test('the port a fallback got is tried first next time', () async {
      final taken = await ServerSocket.bind(InternetAddress.loopbackIPv4, 0);
      addTearDown(taken.close);
      final first = (await repository.start(settings(port: taken.port))).data!;
      expect(first.portFellBack, isTrue);
      await repository.stop();
      final second = (await repository.start(settings(port: taken.port))).data!;
      expect(second.port, first.port);
    });
  });
}
