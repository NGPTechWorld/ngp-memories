import 'package:get/get.dart';

import 'package:laptop_app/core/services/settings/language_service.dart';
import 'package:laptop_app/data/enums/legal_document.dart';
import 'package:laptop_app/data/enums/loading_state_enum.dart';
import 'package:laptop_app/data/repos/legal_repository.dart';

/// One legal page, in the UI language; it reloads when the language changes.
class LegalController extends GetxController {
  LegalController(this.document);

  final LegalDocument document;
  final LegalRepository _legal = Get.find<LegalRepository>();
  final LanguageService _language = Get.find<LanguageService>();

  final Rx<LoadingState> state = LoadingState.idle.obs;
  final RxString text = ''.obs;
  Worker? _languageWorker;

  @override
  void onInit() {
    super.onInit();
    _languageWorker = ever(_language.languageCode, (_) => load());
    load();
  }

  Future<void> load() async {
    state.value = LoadingState.loading;
    final result = await _legal.load(document, _language.languageCode.value);
    if (!result.success) {
      state.value = LoadingState.hasError;
      return;
    }
    text.value = result.data!;
    state.value = text.value.trim().isEmpty
        ? LoadingState.doneWithNoData
        : LoadingState.doneWithData;
  }

  @override
  void onClose() {
    _languageWorker?.dispose();
    super.onClose();
  }
}
