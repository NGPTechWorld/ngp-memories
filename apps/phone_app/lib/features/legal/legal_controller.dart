import 'package:get/get.dart';

import '/core/services/settings/app_settings_service.dart';
import '/core/utils/string_manager.dart';
import '/data/enums/loading_state_enum.dart';
import '/data/repos/app_info_repository.dart';

/// Shows one legal document (privacy policy or terms) in the app language.
class LegalController extends GetxController {
  LegalController({LegalDocument? document})
    : document = document ?? _fromArguments();

  static LegalDocument _fromArguments() {
    final argument = Get.arguments;
    return argument is LegalDocument ? argument : LegalDocument.privacy;
  }

  final LegalDocument document;
  final AppInfoRepository _appInfo = Get.find<AppInfoRepository>();
  final AppSettingsService _settings = Get.find<AppSettingsService>();

  final Rx<LoadingState> state = LoadingState.idle.obs;
  final RxString markdown = ''.obs;

  String get title => switch (document) {
    LegalDocument.privacy => StringManager.privacyPolicy,
    LegalDocument.terms => StringManager.termsOfUse,
  }.tr;

  @override
  void onInit() {
    super.onInit();
    load();
  }

  Future<void> load() async {
    state.value = LoadingState.loading;
    final result = await _appInfo.legalText(
      document,
      _settings.languageCode.value,
    );
    if (!result.success) {
      state.value = LoadingState.hasError;
      return;
    }
    markdown.value = result.data!;
    state.value = markdown.value.trim().isEmpty
        ? LoadingState.doneWithNoData
        : LoadingState.doneWithData;
  }
}
