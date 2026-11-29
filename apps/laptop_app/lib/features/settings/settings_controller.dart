import 'package:get/get.dart';

import 'package:laptop_app/core/routes/app_navigator.dart';
import 'package:laptop_app/core/routes/app_routes.dart';
import 'package:laptop_app/core/services/desktop/startup_service.dart';
import 'package:laptop_app/core/services/settings/language_service.dart';
import 'package:laptop_app/core/utils/string_manager.dart';
import 'package:laptop_app/data/entity/laptop_settings.dart';
import 'package:laptop_app/data/enums/legal_document.dart';
import 'package:laptop_app/data/models/app_failure.dart';
import 'package:laptop_app/data/repos/server_repository.dart';
import 'package:laptop_app/data/repos/settings_repository.dart';
import 'package:laptop_app/features/widgets/settings_form.dart';

/// Folder, port, computer name and language. Changing the first three restarts the server.
class SettingsController extends GetxController with SettingsForm {
  final SettingsRepository _settings = Get.find<SettingsRepository>();
  final ServerRepository _server = Get.find<ServerRepository>();
  final LanguageService _language = Get.find<LanguageService>();
  final AppNavigator _navigator = Get.find<AppNavigator>();
  final StartupService _startup = Get.find<StartupService>();

  @override
  SettingsRepository get settingsRepository => _settings;

  final RxString languageCode = 'ar'.obs;
  final RxBool isSaving = false.obs;
  final Rxn<AppFailure> failure = Rxn<AppFailure>();

  /// The new settings failed and restarting with the old ones failed too: nothing is running.
  final RxBool rollbackFailed = false.obs;

  /// A translated message for the page to show once; cleared by the page.
  final RxnString message = RxnString();
  LaptopSettings? _current;

  /// Shown on Windows only; applied at once, without the Save button.
  bool get canStartWithSystem => _startup.isSupported;

  /// Store install: the startup task is switched in Windows settings.
  bool get startupManagedByWindows => _startup.isPackaged;

  Future<void> openWindowsStartupSettings() async {
    final opened = await _startup.openWindowsStartupSettings();
    if (!opened) message.value = StringManager.settingsStartupFailed.tr;
  }

  RxBool get startsWithSystem => _startup.enabled;

  Future<void> setStartWithSystem(bool value) async {
    final changed = await _startup.setEnabled(value);
    if (!changed) message.value = StringManager.settingsStartupFailed.tr;
  }

  Future<void> openLegal(LegalDocument document) =>
      _navigator.to(AppRoutes.legalRoute, arguments: document);

  /// True when the chosen folder differs from the running one (phones paired there must pair
  /// again, because each library has its own device list).
  bool get isFolderChanged {
    // Read the observable first, always, so an Obx around this is subscribed before load ends.
    final chosen = libraryPath.value.trim();
    final current = _current;
    return current != null && chosen != current.libraryPath;
  }

  @override
  void onInit() {
    super.onInit();
    load();
  }

  Future<void> load() async {
    final loaded = await _settings.load();
    final settings = loaded.data ?? _settings.defaults();
    _current = settings;
    fillForm(settings);
    languageCode.value = _language.languageCode.value;
  }

  void selectLanguage(String code) => languageCode.value = code;

  Future<void> save() async {
    final current = _current;
    final next = validatedSettings(languageCode: languageCode.value);
    if (next == null || current == null || isSaving.value) return;
    isSaving.value = true;
    failure.value = null;
    rollbackFailed.value = false;
    final restarted = current.needsRestartFor(next) || _server.status == null;
    if (restarted) {
      final started = await _server.start(next);
      if (!started.success) {
        failure.value = started.failure;
        await _rollBack(current);
        isSaving.value = false;
        return;
      }
    }
    final saved = await _settings.save(next);
    if (!saved.success) {
      failure.value = saved.failure;
      // Never keep running on settings that are not on disk: the next launch would use the old
      // ones and phones would see the laptop move.
      if (restarted) await _rollBack(current);
      isSaving.value = false;
      return;
    }
    isSaving.value = false;
    _current = next;
    await _language.apply(next.languageCode);
    message.value = StringManager.settingsSaved.tr;
  }

  /// Puts the server back on the saved settings; flags it when even that fails (the server is
  /// then stopped and the page says so).
  Future<void> _rollBack(LaptopSettings current) async {
    final back = await _server.start(current);
    rollbackFailed.value = !back.success;
  }

  @override
  void onClose() {
    disposeForm();
    super.onClose();
  }
}
