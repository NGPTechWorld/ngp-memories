import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:get/get.dart';
import 'package:laptop_app/data/entity/device_summary.dart';
import 'package:laptop_app/data/entity/lan_address.dart';
import 'package:laptop_app/data/entity/server_status.dart';
import 'package:laptop_app/data/enums/loading_state_enum.dart';
import 'package:laptop_app/data/models/app_failure.dart';
import 'package:laptop_app/features/devices/devices_controller.dart';
import 'package:laptop_app/features/home/home_controller.dart';
import 'package:laptop_app/features/settings/settings_controller.dart';
import 'package:memories_core/memories_core.dart';
import 'package:memories_server/memories_server.dart';

import '../support/fakes.dart';

void main() {
  late Fakes fakes;
  setUp(() async {
    fakes = registerFakes();
    await fakes.server.start(testSettings);
  });
  tearDown(Get.reset);

  const phone = DeviceSummary(
    deviceId: 'd1',
    deviceName: 'Phone A',
    platform: 'android',
    coverage: NoVerifiedBackup(remainingPhotos: 20, remainingVideos: 5),
    itemCount: 25,
  );

  group('HomeController', () {
    Future<HomeController> create() async {
      final controller = HomeController()..onInit();
      await pumpEventQueue();
      return controller;
    }

    test('picks the best address and shows a QR for it', () async {
      final controller = await create();
      expect(controller.state.value, LoadingState.doneWithData);
      expect(controller.selectedAddress.value!.address, '192.168.1.20');
      expect(controller.pairingCode.value!.host, '192.168.1.20');
      expect(controller.status.value!.port, 47321);
      controller.onClose();
    });

    test('choosing another address issues a new code for it', () async {
      final controller = await create();
      controller.selectAddress(
        const LanAddress(interfaceName: 'Ethernet', address: '10.0.0.5'),
      );
      expect(fakes.server.codesFor, ['192.168.1.20', '10.0.0.5']);
      expect(controller.pairingCode.value!.host, '10.0.0.5');
      controller.onClose();
    });

    test('the code counts down and expires; refresh makes a new one', () async {
      final controller = await create();
      fakes.clock.value = DateTime.utc(2026, 11, 28, 12, 4);
      controller.tick();
      expect(controller.codeRemaining, const Duration(minutes: 6));
      expect(controller.isCodeExpired, isFalse);
      fakes.clock.value = DateTime.utc(2026, 11, 28, 12, 10);
      controller.tick();
      expect(controller.isCodeExpired, isTrue);
      fakes.server.codeExpiry = DateTime.utc(2026, 11, 28, 12, 20);
      controller.refreshCode();
      expect(controller.isCodeExpired, isFalse);
      controller.onClose();
    });

    test('no network: no code', () async {
      fakes.server.lan = const [];
      final controller = await create();
      expect(controller.selectedAddress.value, isNull);
      expect(controller.pairingCode.value, isNull);
      controller.onClose();
    });

    test(
      'events build per-device progress; pairing refreshes the code',
      () async {
        fakes.server.deviceList = [phone];
        final controller = await create();
        void emit(ServerEventType type, {int? received, int? size}) =>
            fakes.server.eventsController.add(
              ServerEvent(
                type: type,
                deviceId: 'd1',
                sha256: 'a' * 64,
                receivedBytes: received,
                size: size,
              ),
            );
        emit(ServerEventType.chunk, received: 4, size: 10);
        emit(ServerEventType.chunk, received: 8, size: 10);
        await pumpEventQueue();
        final during = controller.progressFor('d1')!;
        expect(during.chunks, 2);
        expect(during.currentFraction, 0.8);
        expect(during.isActiveAt(fakes.clock.now()), isTrue);

        emit(ServerEventType.verified, received: 10, size: 10);
        emit(ServerEventType.corrupt, size: 10);
        await pumpEventQueue();
        final after = controller.progressFor('d1')!;
        expect(after.verified, 1);
        expect(after.corrupt, 1);
        expect(after.currentFraction, isNull);
        expect(controller.batchTotal(phone), 26);

        emit(ServerEventType.paired);
        await pumpEventQueue();
        expect(fakes.server.codesFor, hasLength(2));
        expect(controller.devices.single.deviceName, 'Phone A');
        controller.onClose();
      },
    );

    test('a removed event drops the phone and its progress', () async {
      fakes.server.deviceList = [phone];
      final controller = await create();
      fakes.server.eventsController.add(
        ServerEvent(
          type: ServerEventType.chunk,
          deviceId: 'd1',
          sha256: 'a' * 64,
          receivedBytes: 1,
          size: 2,
        ),
      );
      await pumpEventQueue();
      expect(controller.progressFor('d1'), isNotNull);
      await fakes.server.removeDevice('d1');
      fakes.server.eventsController.add(
        const ServerEvent(type: ServerEventType.removed, deviceId: 'd1'),
      );
      await pumpEventQueue();
      expect(controller.progressFor('d1'), isNull);
      expect(controller.devices, isEmpty);
      controller.onClose();
    });

    test('a server restart reloads the status', () async {
      final controller = await create();
      await fakes.server.start(testSettings.copyWith(port: 50000));
      await pumpEventQueue();
      expect(controller.status.value!.port, 50000);
      controller.onClose();
    });

    test('server not running is an error state', () async {
      await fakes.server.stop();
      final controller = await create();
      expect(controller.state.value, LoadingState.hasError);
      controller.onClose();
    });

    test('dismissing the certificate notice hides it', () async {
      fakes.server.status = ServerStatus(
        port: 47321,
        requestedPort: 47321,
        libraryPath: testSettings.libraryPath,
        laptopName: 'MO-LAPTOP',
        certificateSha256: 'c' * 64,
        isAdvertising: true,
        certificateRegeneratedAt: DateTime.utc(2026, 11, 28),
      );
      final controller = await create();
      expect(controller.status.value!.showCertificateNotice, isTrue);
      await controller.dismissCertificateNotice();
      expect(fakes.server.noticeDismissals, 1);
      expect(controller.status.value!.showCertificateNotice, isFalse);
      controller.onClose();
    });

    test('open folder opens the library', () async {
      final controller = await create();
      await controller.openLibrary();
      expect(fakes.settings.opened.single, testSettings.libraryPath);
      controller.onClose();
    });
  });

  group('DevicesController', () {
    test('empty, then a list, then removal keeps a message', () async {
      final controller = DevicesController()..onInit();
      expect(controller.state.value, LoadingState.doneWithNoData);

      fakes.server.deviceList = [phone];
      controller.load();
      expect(controller.state.value, LoadingState.doneWithData);

      await controller.remove(phone);
      expect(fakes.server.removed, ['d1']);
      expect(controller.devices, isEmpty);
      expect(controller.message.value, isNotNull);
      expect(controller.removingId.value, isNull);
      controller.onClose();
    });
  });

  group('SettingsController', () {
    Future<SettingsController> create() async {
      final controller = SettingsController()..onInit();
      await pumpEventQueue();
      return controller;
    }

    test('start with Windows switches at once, without Save', () async {
      final controller = await create();
      expect(controller.canStartWithSystem, isTrue);

      await controller.setStartWithSystem(true);
      expect(fakes.startup.command, contains('--autostart'));
      expect(controller.startsWithSystem.value, isTrue);

      await controller.setStartWithSystem(false);
      expect(fakes.startup.command, isNull);
      expect(fakes.settings.saved, isEmpty);
    });

    test('a refused startup change says so', () async {
      final controller = await create();
      fakes.startup.failWrites = true;

      await controller.setStartWithSystem(true);

      expect(controller.message.value, isNotNull);
      expect(controller.startsWithSystem.value, isFalse);
    });

    test('language only: saved without a restart', () async {
      final controller = await create();
      final startsBefore = fakes.server.starts.length;
      controller.selectLanguage('en');
      await controller.save();
      expect(fakes.server.starts.length, startsBefore);
      expect(fakes.settings.saved.single.languageCode, 'en');
      expect(fakes.locales, [const Locale('en')]);
      expect(controller.message.value, isNotNull);
    });

    test('a new port restarts the server', () async {
      final controller = await create();
      controller.portController.text = '50000';
      await controller.save();
      expect(fakes.server.starts.last.port, 50000);
      expect(fakes.settings.saved.single.port, 50000);
    });

    test('a folder that fails restores the running settings', () async {
      final controller = await create();
      fakes.server.startFailures['X:/nope'] = const AppFailure(
        FailureCode.libraryUnavailable,
      );
      controller.libraryPath.value = 'X:/nope';
      expect(controller.isFolderChanged, isTrue);
      await controller.save();
      expect(controller.failure.value!.code, FailureCode.libraryUnavailable);
      expect(fakes.server.starts.last, testSettings);
      expect(fakes.settings.saved, isEmpty);
      expect(controller.isSaving.value, isFalse);
    });

    test(
      'when the old settings fail too, the page says nothing runs',
      () async {
        final controller = await create();
        fakes.server.startFailures['X:/nope'] = const AppFailure(
          FailureCode.libraryUnavailable,
        );
        fakes.server.startFailures[testSettings.libraryPath] = const AppFailure(
          FailureCode.libraryUnavailable,
        );
        controller.libraryPath.value = 'X:/nope';
        await controller.save();
        expect(controller.rollbackFailed.value, isTrue);
        expect(fakes.server.status, isNull);
      },
    );

    test(
      'a save failure after a restart goes back to the saved settings',
      () async {
        final controller = await create();
        fakes.settings.failSave = true;
        controller.portController.text = '50000';
        await controller.save();
        expect(controller.failure.value!.code, FailureCode.settingsUnavailable);
        expect(fakes.server.starts.map((s) => s.port), [47321, 50000, 47321]);
        expect(fakes.server.status!.port, 47321);
        expect(controller.rollbackFailed.value, isFalse);
      },
    );

    test('invalid port is not saved', () async {
      final controller = await create();
      controller.portController.text = 'abc';
      await controller.save();
      expect(controller.portError.value, isNotNull);
      expect(fakes.settings.saved, isEmpty);
    });
  });
}
