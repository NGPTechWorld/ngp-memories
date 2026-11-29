import 'dart:convert';
import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:get/get.dart';
import 'package:laptop_app/core/themes/theme_manager.dart';
import 'package:laptop_app/core/translations/app_translation.dart';
import 'package:laptop_app/core/utils/formatters.dart';
import 'package:laptop_app/data/entity/device_summary.dart';
import 'package:laptop_app/data/models/app_failure.dart';
import 'package:laptop_app/features/devices/devices_controller.dart';
import 'package:laptop_app/features/first_run/first_run_controller.dart';
import 'package:laptop_app/features/first_run/first_run_page.dart';
import 'package:laptop_app/features/gallery/gallery_controller.dart';
import 'package:laptop_app/features/home/home_controller.dart';
import 'package:laptop_app/features/settings/settings_controller.dart';
import 'package:laptop_app/features/shell/shell_controller.dart';
import 'package:laptop_app/features/shell/shell_page.dart';
import 'package:laptop_app/features/splash/splash_controller.dart';
import 'package:laptop_app/features/splash/splash_page.dart';
import 'package:memories_core/memories_core.dart';

import '../support/fakes.dart';

Map<String, String> _lang(String code) => Map<String, String>.from(
  jsonDecode(File('assets/lang/$code.json').readAsStringSync()) as Map,
);

/// Every page renders in RTL at desktop sizes without layout or GetX errors.
void main() {
  final translations = AppTranslations({'ar': _lang('ar'), 'en': _lang('en')});
  late Fakes fakes;

  setUp(() async {
    fakes = registerFakes();
    await fakes.server.start(testSettings);
    fakes.server.deviceList = [
      DeviceSummary(
        deviceId: 'd1',
        deviceName: 'Galaxy',
        platform: 'android',
        coverage: CoveredThrough(
          day: DateTime(2026, 11, 26),
          remainingPhotos: 17,
          remainingVideos: 2,
        ),
        itemCount: 40,
        lastSeenAt: DateTime.utc(2026, 11, 28, 11),
        lastInventoryAt: DateTime.utc(2026, 11, 28, 10, 30),
      ),
    ];
  });
  tearDown(Get.reset);

  Future<void> pump(WidgetTester tester, Widget page, {double width = 1280}) {
    tester.view.physicalSize = Size(width, 900);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    return tester.pumpWidget(
      GetMaterialApp(
        translations: translations,
        locale: const Locale('ar'),
        supportedLocales: AppTranslations.supportedLocales,
        localizationsDelegates: const [
          GlobalMaterialLocalizations.delegate,
          GlobalWidgetsLocalizations.delegate,
          GlobalCupertinoLocalizations.delegate,
        ],
        theme: ThemeManager.build(Brightness.light, 'ar'),
        home: page,
      ),
    );
  }

  void putShellControllers() {
    Get.put(ShellController());
    Get.put(HomeController());
    Get.put(GalleryController());
    Get.put(DevicesController());
    Get.put(SettingsController());
  }

  for (final width in [1280.0, 760.0]) {
    testWidgets('shell: home, devices, settings at $width px', (tester) async {
      fakes.settings.loadDelay = const Duration(milliseconds: 50);
      putShellControllers();
      await pump(tester, const ShellPage(), width: width);
      await tester.pump();
      expect(tester.takeException(), isNull);
      expect(find.text('اقرن هاتفًا'), findsOneWidget);
      // The QR expiry and last activity use the 12-hour clock.
      final expiry = Formatters.clock(
        fakes.server.codeExpiry.toLocal(),
        language: 'ar',
      );
      expect(find.textContaining('الساعة $expiry'), findsOneWidget);
      expect(find.textContaining(RegExp('[صم]\$')), findsWidgets);
      expect(find.text('صورك حتى الخميس محفوظة ومتحقَّق منها'), findsOneWidget);

      Get.find<ShellController>().selectTab(1);
      await tester.pump();
      expect(tester.takeException(), isNull);
      expect(find.textContaining('لا توجد ملفات متحقَّق منها'), findsOneWidget);

      Get.find<ShellController>().selectTab(2);
      await tester.pump();
      expect(tester.takeException(), isNull);
      expect(find.text('الهواتف المقترنة'), findsOneWidget);
      final inventoryAt = Formatters.clock(
        DateTime.utc(2026, 11, 28, 10, 30).toLocal(),
        language: 'ar',
      );
      expect(find.textContaining('آخر قائمة صور'), findsWidgets);
      expect(find.textContaining(inventoryAt), findsWidgets);

      Get.find<ShellController>().selectTab(3);
      await tester.pump();
      expect(tester.takeException(), isNull);
      await tester.pump(const Duration(milliseconds: 100));
      expect(tester.takeException(), isNull);
      expect(find.text('اللغة'), findsOneWidget);
      // Stop the home ticker before the test ends.
      Get.find<HomeController>().onClose();
    });
  }

  testWidgets('devices: remove asks first, then removes', (tester) async {
    putShellControllers();
    await pump(tester, const ShellPage());
    Get.find<ShellController>().selectTab(2);
    await tester.pump();
    await tester.tap(find.widgetWithText(OutlinedButton, 'إزالة'));
    await tester.pumpAndSettle();
    expect(find.text('إزالة Galaxy؟'), findsOneWidget);
    await tester.tap(find.widgetWithText(FilledButton, 'إزالة'));
    await tester.pumpAndSettle();
    expect(fakes.server.removed, ['d1']);
    expect(find.text('أُزيل Galaxy. ملفاته باقية في المكتبة.'), findsOneWidget);
    Get.find<HomeController>().onClose();
  });

  testWidgets('splash shows the corrupt-index screen', (tester) async {
    fakes.server.startFailures[testSettings.libraryPath] = const AppFailure(
      FailureCode.indexCorrupt,
      detail: 'D:/lib/.ngp/index/blobs.json',
    );
    Get.put(SplashController());
    await pump(tester, const SplashPage());
    await tester.pumpAndSettle();
    expect(tester.takeException(), isNull);
    expect(find.textContaining('ملف الفهرس'), findsOneWidget);
    expect(find.text('الملف: D:/lib/.ngp/index/blobs.json'), findsOneWidget);
    expect(find.text('افتح المجلد'), findsOneWidget);
    expect(find.text('أعد المحاولة'), findsOneWidget);
  });

  testWidgets('first run renders', (tester) async {
    Get.put(FirstRunController());
    await pump(tester, const FirstRunPage());
    await tester.pump();
    expect(tester.takeException(), isNull);
    expect(find.text('أهلاً بـ NGP Memories'), findsOneWidget);
  });
}
