import 'package:flutter/material.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:get/get.dart';

import '/core/routes/app_routes.dart';
import '/core/routes/navigation_manager.dart';
import '/core/services/settings/app_settings_service.dart';
import '/core/themes/theme_manager.dart';
import '/core/translations/app_translation.dart';

class MyApp extends StatelessWidget {
  const MyApp({super.key});

  @override
  Widget build(BuildContext context) {
    final settings = Get.find<AppSettingsService>();
    return Obx(() {
      final lang = settings.languageCode.value;
      return GetMaterialApp(
        title: 'NGP Memories',
        debugShowCheckedModeBanner: false,
        translations: AppTranslations(),
        locale: Locale(lang),
        fallbackLocale: AppTranslations.defaultLocale,
        supportedLocales: AppTranslations.supportedLocales,
        localizationsDelegates: const [
          GlobalMaterialLocalizations.delegate,
          GlobalWidgetsLocalizations.delegate,
          GlobalCupertinoLocalizations.delegate,
        ],
        theme: ThemeManager.light(lang),
        darkTheme: ThemeManager.dark(lang),
        themeMode: ThemeMode.system,
        initialRoute: AppRoutes.splashRoute,
        getPages: NavigationManager.getPages,
      );
    });
  }
}
