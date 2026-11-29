import 'package:flutter/widgets.dart';
import 'package:get/get.dart';

import 'package:laptop_app/core/utils/string_manager.dart';
import 'package:laptop_app/data/entity/laptop_settings.dart';
import 'package:laptop_app/data/repos/settings_repository.dart';

/// Folder, name and port fields with validation, shared by first run and settings.
mixin SettingsForm on GetxController {
  SettingsRepository get settingsRepository;

  final RxString libraryPath = ''.obs;
  final TextEditingController nameController = TextEditingController();
  final TextEditingController portController = TextEditingController();

  /// Translation keys of the current field errors; null when valid.
  final RxnString folderError = RxnString();
  final RxnString nameError = RxnString();
  final RxnString portError = RxnString();

  void fillForm(LaptopSettings settings) {
    libraryPath.value = settings.libraryPath;
    nameController.text = settings.laptopName;
    portController.text = '${settings.port}';
  }

  Future<void> pickFolder() async {
    final picked = await settingsRepository.pickFolder(
      initialPath: libraryPath.value,
    );
    final path = picked.data;
    if (picked.success && path != null && path.isNotEmpty) {
      libraryPath.value = path;
      folderError.value = null;
    }
  }

  /// The settings in the form, or null (with the field errors set) when a field is invalid.
  LaptopSettings? validatedSettings({required String languageCode}) {
    final name = nameController.text.trim();
    final port = int.tryParse(portController.text.trim());
    folderError.value = libraryPath.value.trim().isEmpty
        ? StringManager.errorFolderEmpty
        : null;
    nameError.value = name.isEmpty ? StringManager.errorNameEmpty : null;
    portError.value = LaptopSettings.isValidPort(port)
        ? null
        : StringManager.errorPortInvalid;
    if (folderError.value != null ||
        nameError.value != null ||
        portError.value != null) {
      return null;
    }
    return LaptopSettings(
      libraryPath: libraryPath.value.trim(),
      laptopName: name,
      port: port!,
      languageCode: languageCode,
    );
  }

  void disposeForm() {
    nameController.dispose();
    portController.dispose();
  }
}
