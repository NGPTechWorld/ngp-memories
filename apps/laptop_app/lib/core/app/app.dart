import 'package:flutter/material.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:get/get.dart';

import 'package:laptop_app/core/routes/app_routes.dart';
import 'package:laptop_app/core/routes/navigation_manager.dart';
import 'package:laptop_app/core/services/settings/language_service.dart';
import 'package:laptop_app/core/themes/theme_manager.dart';
import 'package:laptop_app/core/translations/app_translation.dart';
import 'package:laptop_app/core/utils/string_manager.dart';

class MyApp extends StatelessWidget {
  const MyApp({super.key, required this.translations});

  final AppTranslations translations;

  @override
  Widget build(BuildContext context) {
    final language = Get.find<LanguageService>();
    // The theme depends on the language: font family and line heights differ for ar / en.
    return Obx(() {
      final code = language.languageCode.value;
      return GetMaterialApp(
        onGenerateTitle: (_) => StringManager.appTitle.tr,
        debugShowCheckedModeBanner: false,
        translations: translations,
        locale: Locale(code),
        fallbackLocale: AppTranslations.defaultLocale,
        supportedLocales: AppTranslations.supportedLocales,
        localizationsDelegates: const [
          GlobalMaterialLocalizations.delegate,
          GlobalWidgetsLocalizations.delegate,
          GlobalCupertinoLocalizations.delegate,
        ],
        theme: ThemeManager.build(Brightness.light, code),
        darkTheme: ThemeManager.build(Brightness.dark, code),
        themeMode: ThemeMode.system,
        initialRoute: AppRoutes.splashRoute,
        getPages: NavigationManager.getPages,
      );
    });
  }
}

/// Shown when another instance already holds the library: two servers on one index would lose
/// updates.
class AlreadyRunningApp extends StatelessWidget {
  const AlreadyRunningApp({super.key, required this.translations});

  final AppTranslations translations;

  @override
  Widget build(BuildContext context) => GetMaterialApp(
    debugShowCheckedModeBanner: false,
    translations: translations,
    locale: AppTranslations.defaultLocale,
    supportedLocales: AppTranslations.supportedLocales,
    localizationsDelegates: const [
      GlobalMaterialLocalizations.delegate,
      GlobalWidgetsLocalizations.delegate,
      GlobalCupertinoLocalizations.delegate,
    ],
    theme: ThemeManager.build(Brightness.light, 'ar'),
    darkTheme: ThemeManager.build(Brightness.dark, 'ar'),
    home: Builder(
      builder: (context) {
        final text = Theme.of(context).textTheme;
        return Scaffold(
          body: Center(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                Text(
                  StringManager.alreadyRunningTitle.tr,
                  style: text.headlineSmall,
                ),
                Text(
                  StringManager.alreadyRunningBody.tr,
                  style: text.bodyLarge,
                ),
              ],
            ),
          ),
        );
      },
    ),
  );
}
