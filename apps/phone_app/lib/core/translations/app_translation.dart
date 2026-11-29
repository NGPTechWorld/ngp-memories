import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:get/get.dart';
import 'package:intl/date_symbol_data_local.dart';

/// GetX translations loaded from `assets/lang/ar.json` and `en.json`. Arabic is the default.
class AppTranslations extends Translations {
  static Map<String, Map<String, String>> _keysMap = const {};

  @override
  Map<String, Map<String, String>> get keys => _keysMap;

  static Map<String, Map<String, String>> get keysMap => _keysMap;

  static const Locale defaultLocale = Locale('ar');

  static List<Locale> get supportedLocales => const [
    Locale('ar'),
    Locale('en'),
  ];

  static Future<void> init([AssetBundle? bundle]) async {
    final assets = bundle ?? rootBundle;
    final en = await assets.loadString('assets/lang/en.json');
    final ar = await assets.loadString('assets/lang/ar.json');
    _keysMap = {
      'en': Map<String, String>.from(json.decode(en) as Map),
      'ar': Map<String, String>.from(json.decode(ar) as Map),
    };
    await initializeDateFormatting('ar');
    await initializeDateFormatting('en');
  }

  /// For code that runs without a `GetMaterialApp` (the background isolate, tests).
  static void activate(String languageCode) {
    Get.clearTranslations();
    Get.addTranslations(_keysMap);
    Get.locale = Locale(languageCode);
  }
}
