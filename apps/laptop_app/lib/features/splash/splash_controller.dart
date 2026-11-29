import 'package:get/get.dart';
import 'package:path/path.dart' as p;

import 'package:laptop_app/core/routes/app_navigator.dart';
import 'package:laptop_app/core/routes/app_routes.dart';
import 'package:laptop_app/data/entity/laptop_settings.dart';
import 'package:laptop_app/data/enums/loading_state_enum.dart';
import 'package:laptop_app/data/models/app_failure.dart';
import 'package:laptop_app/data/repos/server_repository.dart';
import 'package:laptop_app/data/repos/settings_repository.dart';

/// Reads the settings and starts the server: first run when there are none, home when it starts,
/// a recoverable error screen when it cannot (corrupt index: open folder + retry; nothing is
/// ever deleted).
class SplashController extends GetxController {
  final SettingsRepository _settings = Get.find<SettingsRepository>();
  final ServerRepository _server = Get.find<ServerRepository>();
  final AppNavigator _navigator = Get.find<AppNavigator>();

  final Rx<LoadingState> state = LoadingState.loading.obs;
  final Rxn<AppFailure> failure = Rxn<AppFailure>();
  final RxBool isOpeningFolder = false.obs;
  LaptopSettings? _loaded;

  bool get isIndexCorrupt => failure.value?.code == FailureCode.indexCorrupt;

  @override
  void onReady() {
    super.onReady();
    boot();
  }

  Future<void> boot() async {
    state.value = LoadingState.loading;
    failure.value = null;
    final loaded = await _settings.load();
    if (!loaded.success) return _fail(loaded.failure!);
    final settings = loaded.data;
    if (settings == null) {
      await _navigator.offAll(AppRoutes.firstRunRoute);
      return;
    }
    _loaded = settings;
    final started = await _server.start(settings);
    if (!started.success) return _fail(started.failure!);
    await _navigator.offAll(AppRoutes.shellRoute);
  }

  void _fail(AppFailure value) {
    failure.value = value;
    state.value = LoadingState.hasError;
  }

  /// The folder holding the broken file, or the library when the failure names none.
  Future<void> openFolder() async {
    final detail = failure.value?.detail;
    final path = isIndexCorrupt && detail != null
        ? p.dirname(detail)
        : _loaded?.libraryPath;
    if (path == null) return;
    isOpeningFolder.value = true;
    await _settings.openFolder(path);
    isOpeningFolder.value = false;
  }

  /// First run again, prefilled with the current settings.
  Future<void> chooseAnotherFolder() =>
      _navigator.offAll(AppRoutes.firstRunRoute, arguments: _loaded);
}
