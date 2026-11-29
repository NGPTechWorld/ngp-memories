import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:get/get.dart';

/// GetX translations loaded from `assets/lang/ar.json` and `en.json`. Arabic is the default.
class AppTranslations extends Translations {
  AppTranslations(this._keys);

  final Map<String, Map<String, String>> _keys;

  @override
  Map<String, Map<String, String>> get keys => _keys;

  static const Locale defaultLocale = Locale('ar');
  static const List<Locale> supportedLocales = [Locale('ar'), Locale('en')];

  static Future<AppTranslations> load([AssetBundle? bundle]) async {
    final assets = bundle ?? rootBundle;
    Future<Map<String, String>> read(String code) async =>
        Map<String, String>.from(
          jsonDecode(await assets.loadString('assets/lang/$code.json')) as Map,
        );
    return AppTranslations({'ar': await read('ar'), 'en': await read('en')});
  }
}
