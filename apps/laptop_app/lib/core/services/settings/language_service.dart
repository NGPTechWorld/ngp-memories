import 'package:flutter/widgets.dart';
import 'package:get/get.dart';

/// The UI language. The theme reads [languageCode] to pick the font and line heights.
class LanguageService extends GetxService {
  LanguageService({
    String initialCode = 'ar',
    Future<void> Function(Locale locale)? updateLocale,
  }) : languageCode = initialCode.obs,
       _updateLocale = updateLocale ?? Get.updateLocale;

  final RxString languageCode;
  final Future<void> Function(Locale locale) _updateLocale;

  static const List<String> supported = ['ar', 'en'];

  Locale get locale => Locale(languageCode.value);

  Future<void> apply(String code) async {
    if (!supported.contains(code) || code == languageCode.value) return;
    languageCode.value = code;
    await _updateLocale(Locale(code));
  }
}
