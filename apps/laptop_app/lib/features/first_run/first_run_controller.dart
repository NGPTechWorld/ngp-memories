import 'package:get/get.dart';

import 'package:laptop_app/core/routes/app_navigator.dart';
import 'package:laptop_app/core/routes/app_routes.dart';
import 'package:laptop_app/core/services/settings/language_service.dart';
import 'package:laptop_app/data/entity/laptop_settings.dart';
import 'package:laptop_app/data/models/app_failure.dart';
import 'package:laptop_app/data/repos/server_repository.dart';
import 'package:laptop_app/data/repos/settings_repository.dart';
import 'package:laptop_app/features/widgets/settings_form.dart';

/// Pick the library folder, the computer name and the port, then start.
class FirstRunController extends GetxController with SettingsForm {
  final SettingsRepository _settings = Get.find<SettingsRepository>();
  final ServerRepository _server = Get.find<ServerRepository>();
  final LanguageService _language = Get.find<LanguageService>();
  final AppNavigator _navigator = Get.find<AppNavigator>();

  @override
  SettingsRepository get settingsRepository => _settings;

  final RxBool isSubmitting = false.obs;
  final Rxn<AppFailure> failure = Rxn<AppFailure>();

  @override
  void onInit() {
    super.onInit();
    final previous = Get.arguments;
    fillForm(previous is LaptopSettings ? previous : _settings.defaults());
  }

  /// Starts the server first and saves only settings that work, so a bad folder never becomes
  /// the saved one.
  Future<void> submit() async {
    final settings = validatedSettings(
      languageCode: _language.languageCode.value,
    );
    if (settings == null || isSubmitting.value) return;
    isSubmitting.value = true;
    failure.value = null;
    final started = await _server.start(settings);
    if (!started.success) {
      failure.value = started.failure;
      isSubmitting.value = false;
      return;
    }
    final saved = await _settings.save(settings);
    isSubmitting.value = false;
    if (!saved.success) {
      failure.value = saved.failure;
      await _server.stop();
      return;
    }
    await _navigator.offAll(AppRoutes.shellRoute);
  }

  @override
  void onClose() {
    disposeForm();
    super.onClose();
  }
}
