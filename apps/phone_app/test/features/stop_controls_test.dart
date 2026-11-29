import 'dart:async';

import 'package:flutter_test/flutter_test.dart';
import 'package:get/get.dart';
import 'package:memories_core/memories_core.dart';
import 'package:phone_app/core/translations/app_translation.dart';
import 'package:phone_app/data/entity/backup_status_entity.dart';
import 'package:phone_app/data/enums/run_kind.dart';
import 'package:phone_app/data/repos/restore_repository.dart';
import 'package:phone_app/features/home/home_controller.dart';
import 'package:phone_app/features/restore/restore_controller.dart';

import '../support/feature_fakes.dart';

void main() {
  late FeatureFakes fakes;
  late List<bool> asked;

  setUpAll(loadTranslations);
  setUp(() {
    Get.testMode = true;
    AppTranslations.activate('ar');
    fakes = FeatureFakes();
    asked = [];
  });
  tearDown(Get.reset);

  /// The confirmation, answered [yes] without a dialog. Records whether it was the restore one.
  Future<bool> Function({required bool restore}) answer(bool yes) =>
      ({required bool restore}) async {
        asked.add(restore);
        return yes;
      };

  group('home «إيقاف»', () {
    Future<HomeController> runningBackup(bool yes) async {
      final controller = HomeController(confirm: answer(yes));
      Get.put(controller);
      await pumpEventQueue();
      controller.isRunning.value = true;
      return controller;
    }

    test('answered «متابعة النسخ»: nothing stops', () async {
      final controller = await runningBackup(false);
      await controller.requestStop();
      expect(asked, [false]);
      expect(fakes.backup.cancelled, isFalse);
    });

    test('answered «إيقاف»: the backup stops', () async {
      final controller = await runningBackup(true);
      await controller.requestStop();
      expect(fakes.backup.cancelled, isTrue);
    });

    test('a restore running in the app gets the restore question', () async {
      final controller = HomeController(confirm: answer(true));
      Get.put(controller);
      await pumpEventQueue();
      fakes.restore.isRunning = true;
      await controller.requestStop();
      expect(asked, [true]);
      expect(fakes.restore.cancelled, isTrue);
      expect(fakes.backup.cancelled, isFalse);
    });

    test('a background run is asked to stop through the status', () async {
      fakes.status.held = const HeldRunEntity(kind: RunKind.scheduledBackup);
      final controller = HomeController(confirm: answer(true));
      Get.put(controller);
      await pumpEventQueue();
      expect(controller.canStopOtherRun, isTrue);

      await controller.requestStop();
      expect(fakes.status.stopRequests, 1);
      expect(controller.notice.value, isNotNull);
    });

    test('a background run left alone when the answer is no', () async {
      fakes.status.held = const HeldRunEntity(kind: RunKind.automaticBackup);
      final controller = HomeController(confirm: answer(false));
      Get.put(controller);
      await pumpEventQueue();
      await controller.requestStop();
      expect(fakes.status.stopRequests, 0);
    });

    test('«إيقاف» on the notification asks to confirm', () async {
      final controller = await runningBackup(true);
      fakes.notifications.stops.add(null);
      await pumpEventQueue();
      expect(asked, [false]);
      expect(fakes.backup.cancelled, isTrue);
      controller.onClose();
    });

    test('the app opened by «إيقاف» asks once at start', () async {
      fakes.status.held = const HeldRunEntity(kind: RunKind.automaticBackup);
      fakes.notifications.launchedByStop = true;
      Get.put(HomeController(confirm: answer(true)));
      await pumpEventQueue();
      expect(asked, [false]);
      expect(fakes.status.stopRequests, 1);
    });

    test('nothing running: no question', () async {
      final controller = HomeController(confirm: answer(true));
      Get.put(controller);
      await pumpEventQueue();
      await controller.requestStop();
      expect(asked, isEmpty);
    });
  });

  group('restore page «إيقاف»', () {
    const source = RestoreSource(
      device: DeviceInfo(
        deviceId: 'dev-1',
        deviceName: 'Pixel',
        platform: 'android',
      ),
      items: [],
      photos: 1,
      videos: 0,
    );

    Future<RestoreController> running(bool yes) async {
      final controller = RestoreController(confirm: answer(yes));
      controller.selected.value = source;
      final gate = Completer<void>();
      fakes.restore.gate = gate;
      unawaited(controller.startRestore());
      await pumpEventQueue();
      addTearDown(() {
        if (!gate.isCompleted) gate.complete();
      });
      return controller;
    }

    test('no: the restore goes on', () async {
      final controller = await running(false);
      await controller.requestStop();
      expect(asked, [true]);
      expect(fakes.restore.cancelled, isFalse);
    });

    test('yes: the restore stops', () async {
      final controller = await running(true);
      await controller.requestStop();
      expect(fakes.restore.cancelled, isTrue);
    });
  });
}
