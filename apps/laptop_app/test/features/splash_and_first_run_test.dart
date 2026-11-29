import 'package:flutter_test/flutter_test.dart';
import 'package:get/get.dart';
import 'package:laptop_app/core/routes/app_routes.dart';
import 'package:laptop_app/core/utils/string_manager.dart';
import 'package:laptop_app/data/enums/loading_state_enum.dart';
import 'package:laptop_app/data/models/app_failure.dart';
import 'package:laptop_app/data/models/app_response.dart';
import 'package:laptop_app/features/first_run/first_run_controller.dart';
import 'package:laptop_app/features/splash/splash_controller.dart';

import '../support/fakes.dart';

void main() {
  late Fakes fakes;
  setUp(() => fakes = registerFakes());
  tearDown(Get.reset);

  group('SplashController', () {
    test('no settings → first run', () async {
      fakes.settings.loadResult = AppResponse.ok(null);
      await SplashController().boot();
      expect(fakes.navigator.visits.single.$1, AppRoutes.firstRunRoute);
      expect(fakes.server.starts, isEmpty);
    });

    test('settings → starts the server → home', () async {
      await SplashController().boot();
      expect(fakes.server.starts.single, testSettings);
      expect(fakes.navigator.visits.single.$1, AppRoutes.shellRoute);
    });

    test('a corrupt index is an error screen that opens the file folder '
        'and retries', () async {
      fakes.server.startFailures[testSettings.libraryPath] = const AppFailure(
        FailureCode.indexCorrupt,
        detail: 'D:/Pictures/NGP Memories/.ngp/index/devices.json',
      );
      final controller = SplashController();
      await controller.boot();
      expect(controller.state.value, LoadingState.hasError);
      expect(controller.isIndexCorrupt, isTrue);
      expect(fakes.navigator.visits, isEmpty);

      await controller.openFolder();
      expect(
        fakes.settings.opened.single,
        'D:/Pictures/NGP Memories/.ngp/index',
      );

      fakes.server.startFailures.clear();
      await controller.boot();
      expect(fakes.navigator.visits.single.$1, AppRoutes.shellRoute);
    });

    test('choose another folder goes to first run with the settings', () async {
      fakes.server.startFailures[testSettings.libraryPath] = const AppFailure(
        FailureCode.libraryUnavailable,
      );
      final controller = SplashController();
      await controller.boot();
      await controller.chooseAnotherFolder();
      expect(fakes.navigator.visits.single, (
        AppRoutes.firstRunRoute,
        testSettings,
      ));
    });
  });

  group('FirstRunController', () {
    FirstRunController create() {
      final controller = FirstRunController();
      controller.onInit();
      return controller;
    }

    test('prefills the defaults', () {
      final controller = create();
      expect(controller.libraryPath.value, testSettings.libraryPath);
      expect(controller.nameController.text, 'MO-LAPTOP');
      expect(controller.portController.text, '47321');
    });

    test('validates the fields and starts nothing when invalid', () async {
      final controller = create();
      controller.libraryPath.value = ' ';
      controller.nameController.text = '';
      controller.portController.text = '80';
      await controller.submit();
      expect(controller.folderError.value, StringManager.errorFolderEmpty);
      expect(controller.nameError.value, StringManager.errorNameEmpty);
      expect(controller.portError.value, StringManager.errorPortInvalid);
      expect(fakes.server.starts, isEmpty);
    });

    test('picks a folder, starts, saves, goes home', () async {
      final controller = create();
      fakes.settings.picked = 'E:/Backups';
      await controller.pickFolder();
      controller.nameController.text = '  Mohamad laptop ';
      await controller.submit();
      final expected = testSettings.copyWith(
        libraryPath: 'E:/Backups',
        laptopName: 'Mohamad laptop',
      );
      expect(fakes.server.starts.single, expected);
      expect(fakes.settings.saved.single, expected);
      expect(fakes.navigator.visits.single.$1, AppRoutes.shellRoute);
    });

    test('a server failure is shown and nothing is saved', () async {
      fakes.server.startFailures[testSettings.libraryPath] = const AppFailure(
        FailureCode.libraryUnavailable,
      );
      final controller = create();
      await controller.submit();
      expect(controller.failure.value!.code, FailureCode.libraryUnavailable);
      expect(fakes.settings.saved, isEmpty);
      expect(fakes.navigator.visits, isEmpty);
      expect(controller.isSubmitting.value, isFalse);
    });
  });
}
