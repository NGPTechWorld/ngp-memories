import 'dart:convert';
import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:get/get.dart';
import 'package:laptop_app/core/themes/theme_manager.dart';
import 'package:laptop_app/core/translations/app_translation.dart';
import 'package:laptop_app/data/entity/gallery_item.dart';
import 'package:laptop_app/data/models/app_failure.dart';
import 'package:laptop_app/features/gallery/gallery_controller.dart';
import 'package:laptop_app/features/gallery/gallery_page.dart';
import 'package:laptop_app/features/gallery/gallery_viewer_page.dart';
import 'package:memories_core/memories_core.dart';

import '../support/fakes.dart';

Map<String, String> _lang(String code) => Map<String, String>.from(
  jsonDecode(File('assets/lang/$code.json').readAsStringSync()) as Map,
);

void main() {
  final translations = AppTranslations({'ar': _lang('ar'), 'en': _lang('en')});
  late Fakes fakes;

  final clip = galleryItem(
    'clip.mp4',
    type: MediaType.video,
    takenAt: DateTime.utc(2026, 11, 22, 10),
    albums: ['Trip'],
  );
  final beach = galleryItem(
    'beach.jpg',
    takenAt: DateTime.utc(2026, 11, 20, 10),
    albums: ['Trip'],
  );
  final old = galleryItem('old.jpg', takenAt: DateTime.utc(2025, 6, 15, 10));

  setUp(() async {
    fakes = registerFakes();
    await fakes.server.start(testSettings);
    fakes.gallery.library = [
      GalleryDevice(
        deviceId: 'd1',
        deviceName: 'Galaxy',
        platform: 'android',
        items: [beach, clip, old],
      ),
    ];
  });
  tearDown(Get.reset);

  Future<void> pump(WidgetTester tester) async {
    tester.view.physicalSize = const Size(1280, 900);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    Get.put(GalleryController());
    await tester.pumpWidget(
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
        home: const Scaffold(body: GalleryPage()),
      ),
    );
    await tester.pumpAndSettle();
  }

  testWidgets('phone → month or album → grid → viewer, in RTL', (tester) async {
    await pump(tester);
    expect(tester.takeException(), isNull);
    expect(
      Directionality.of(tester.element(find.byType(GalleryPage))),
      TextDirection.rtl,
    );
    expect(find.text('Galaxy'), findsOneWidget);
    expect(find.text('٣ ملف'), findsOneWidget);

    await tester.tap(find.text('Galaxy'));
    await tester.pumpAndSettle();
    expect(find.text('كل الملفات'), findsOneWidget);
    expect(find.text('تشرين الثاني ٢٠٢٦'), findsOneWidget);
    expect(find.text('حزيران ٢٠٢٥'), findsOneWidget);

    await tester.tap(find.text('حسب الألبوم'));
    await tester.pumpAndSettle();
    expect(find.text('Trip'), findsOneWidget);
    expect(find.text('بدون ألبوم'), findsOneWidget);

    await tester.tap(find.text('كل الملفات'));
    await tester.pumpAndSettle();
    expect(tester.takeException(), isNull);
    for (final name in ['clip.mp4', 'beach.jpg', 'old.jpg']) {
      expect(find.byTooltip(name), findsOneWidget, reason: name);
    }
    // Videos get a play placeholder, never a decoded image.
    expect(find.byIcon(Icons.play_circle_outline_rounded), findsOneWidget);

    await tester.enterText(find.byType(TextField), 'bea');
    await tester.pumpAndSettle();
    expect(find.byTooltip('beach.jpg'), findsOneWidget);
    expect(find.byTooltip('clip.mp4'), findsNothing);

    await tester.enterText(find.byType(TextField), 'zzz');
    await tester.pumpAndSettle();
    expect(find.text('لا توجد ملفات تطابق البحث.'), findsOneWidget);

    await tester.enterText(find.byType(TextField), '');
    await tester.tap(find.text('فيديوهات'));
    await tester.pumpAndSettle();
    expect(find.byTooltip('clip.mp4'), findsOneWidget);
    expect(find.byTooltip('beach.jpg'), findsNothing);

    await tester.tap(find.text('الكل'));
    await tester.pumpAndSettle();
    await tester.tap(find.byTooltip('beach.jpg'));
    await tester.pumpAndSettle();
    expect(find.byType(GalleryViewerPage), findsOneWidget);
    expect(find.byType(InteractiveViewer), findsOneWidget);
    expect(find.textContaining('٢ من ٣'), findsOneWidget);

    // RTL: the left arrow goes forward, the right arrow back.
    await tester.sendKeyEvent(LogicalKeyboardKey.arrowLeft);
    await tester.pumpAndSettle();
    expect(find.widgetWithText(AppBar, 'old.jpg'), findsOneWidget);
    await tester.sendKeyEvent(LogicalKeyboardKey.arrowLeft);
    await tester.pumpAndSettle();
    expect(find.widgetWithText(AppBar, 'old.jpg'), findsOneWidget);
    await tester.sendKeyEvent(LogicalKeyboardKey.arrowRight);
    await tester.sendKeyEvent(LogicalKeyboardKey.arrowRight);
    await tester.pumpAndSettle();
    expect(find.widgetWithText(AppBar, 'clip.mp4'), findsOneWidget);
    expect(find.text('يُفتح الفيديو بالبرنامج الافتراضي.'), findsOneWidget);

    await tester.tap(find.byTooltip('اعرض في المجلد'));
    await tester.tap(find.byTooltip('افتح بالبرنامج الافتراضي'));
    await tester.pumpAndSettle();
    expect(fakes.gallery.revealed, [clip.absolutePath]);
    expect(fakes.gallery.opened, [clip.absolutePath]);

    await tester.sendKeyEvent(LogicalKeyboardKey.escape);
    await tester.pumpAndSettle();
    expect(find.byType(GalleryViewerPage), findsNothing);

    await tester.tap(find.byTooltip('رجوع'));
    await tester.pumpAndSettle();
    await tester.tap(find.byTooltip('رجوع'));
    await tester.pumpAndSettle();
    expect(find.text('اختر هاتفًا'), findsOneWidget);
    Get.find<GalleryController>().onClose();
  });

  testWidgets('empty library', (tester) async {
    fakes.gallery.library = [];
    await pump(tester);
    expect(find.textContaining('لا توجد ملفات متحقَّق منها'), findsOneWidget);
  });

  testWidgets('error with retry', (tester) async {
    fakes.gallery.failure = const AppFailure(FailureCode.serverNotRunning);
    await pump(tester);
    expect(find.text('استقبال النسخ متوقف الآن.'), findsOneWidget);
    fakes.gallery.failure = null;
    await tester.tap(find.text('أعد المحاولة'));
    await tester.pumpAndSettle();
    expect(find.text('Galaxy'), findsOneWidget);
  });
}
