import 'dart:convert';
import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:get/get.dart';
import 'package:laptop_app/core/themes/theme_manager.dart';
import 'package:laptop_app/core/translations/app_translation.dart';
import 'package:laptop_app/data/entity/device_summary.dart';
import 'package:laptop_app/data/entity/transfer_progress.dart';
import 'package:laptop_app/features/widgets/coverage_card.dart';
import 'package:laptop_app/features/widgets/coverage_card_model.dart';
import 'package:laptop_app/features/widgets/status_chip.dart';
import 'package:memories_core/memories_core.dart';
import 'package:memories_server/memories_server.dart';

Map<String, String> _lang(String code) => Map<String, String>.from(
  jsonDecode(File('assets/lang/$code.json').readAsStringSync()) as Map,
);

void main() {
  final translations = AppTranslations({'ar': _lang('ar'), 'en': _lang('en')});
  // Saturday 28 Nov 2026, noon local.
  final now = DateTime(2026, 11, 28, 12).toUtc();

  DeviceSummary device(
    Coverage coverage, {
    int items = 30,
    bool? permissionLimited = false,
    bool sentInventory = true,
  }) => DeviceSummary(
    deviceId: 'd1',
    deviceName: 'Galaxy',
    platform: 'android',
    coverage: coverage,
    itemCount: items,
    permissionLimited: permissionLimited,
    lastInventoryAt: sentInventory ? DateTime.utc(2026, 11, 28, 9) : null,
  );

  Future<void> pump(
    WidgetTester tester,
    CoverageCardModel Function() build, {
    String language = 'ar',
  }) async {
    tester.view.physicalSize = const Size(1200, 1600);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(
      GetMaterialApp(
        translations: translations,
        locale: Locale(language),
        supportedLocales: AppTranslations.supportedLocales,
        localizationsDelegates: const [
          GlobalMaterialLocalizations.delegate,
          GlobalWidgetsLocalizations.delegate,
          GlobalCupertinoLocalizations.delegate,
        ],
        theme: ThemeManager.build(Brightness.light, language),
        home: Scaffold(
          body: Builder(builder: (_) => CoverageCard(model: build())),
        ),
      ),
    );
    await tester.pumpAndSettle();
  }

  testWidgets('covered through Thursday, 17 photos left, RTL', (tester) async {
    await pump(
      tester,
      () => CoverageCardModel.from(
        device: device(
          CoveredThrough(
            day: DateTime(2026, 11, 26),
            remainingPhotos: 17,
            remainingVideos: 0,
          ),
        ),
        progress: null,
        nowUtc: now,
        batchTotal: 17,
      ),
    );
    expect(find.text('صورك حتى الخميس محفوظة ومتحقَّق منها'), findsOneWidget);
    expect(find.text('من Galaxy'), findsOneWidget);
    expect(find.text('١٧'), findsOneWidget);
    expect(find.text('صورة ما زالت على الهاتف فقط'), findsOneWidget);
    expect(find.text('فيديو ما زال على الهاتف فقط'), findsNothing);
    expect(find.byIcon(Icons.check_circle_outline_rounded), findsOneWidget);
    expect(find.text('بانتظار النسخ'), findsOneWidget);
    final card = tester.element(find.byType(CoverageCard));
    expect(Directionality.of(card), TextDirection.rtl);
  });

  testWidgets('no verified backup has no check mark, videos counted apart', (
    tester,
  ) async {
    await pump(
      tester,
      () => CoverageCardModel.from(
        device: device(
          const NoVerifiedBackup(remainingPhotos: 3, remainingVideos: 2),
        ),
        progress: null,
        nowUtc: now,
        batchTotal: 5,
      ),
    );
    expect(
      find.text('لا توجد نسخة متحقَّق منها على الحاسوب بعد'),
      findsOneWidget,
    );
    expect(find.byIcon(Icons.check_circle_outline_rounded), findsNothing);
    expect(find.text('٣'), findsOneWidget);
    expect(find.text('٢'), findsOneWidget);
    expect(find.text('فيديو ما زال على الهاتف فقط'), findsOneWidget);
  });

  testWidgets('all safe says so with the verified chip and basis note', (
    tester,
  ) async {
    await pump(
      tester,
      () => CoverageCardModel.from(
        device: device(const AllSafe()),
        progress: null,
        nowUtc: now,
        batchTotal: 0,
      ),
    );
    expect(
      find.text('جميع صورك وفيديوهاتك محفوظة على الحاسوب ومتحقَّق منها.'),
      findsOneWidget,
    );
    expect(find.text('محفوظ ومتحقَّق'), findsOneWidget);
    expect(find.text('وفق آخر قائمة أرسلها الهاتف.'), findsOneWidget);
  });

  testWidgets('a phone with no inventory yet is never "all safe"', (
    tester,
  ) async {
    // An empty inventory computes as AllSafe; the card must not claim it.
    await pump(
      tester,
      () => CoverageCardModel.from(
        device: device(const AllSafe(), items: 0, sentInventory: false),
        progress: null,
        nowUtc: now,
        batchTotal: 0,
      ),
    );
    expect(find.text('لم تصل قائمة الصور من هذا الهاتف بعد.'), findsOneWidget);
    expect(find.textContaining('جميع صورك'), findsNothing);
    expect(find.byType(StatusChip), findsNothing);
  });

  testWidgets('copying shows the batch line and the file progress', (
    tester,
  ) async {
    final progress = const TransferProgress(deviceId: 'd1')
        .apply(
          const ServerEvent(type: ServerEventType.verified, deviceId: 'd1'),
          now,
        )
        .apply(
          ServerEvent(
            type: ServerEventType.chunk,
            deviceId: 'd1',
            sha256: 'a' * 64,
            receivedBytes: 1,
            size: 2,
          ),
          now,
        );
    await pump(
      tester,
      () => CoverageCardModel.from(
        device: device(
          CoveredThrough(
            day: DateTime(2026, 11, 26),
            remainingPhotos: 24,
            remainingVideos: 0,
          ),
        ),
        progress: progress,
        nowUtc: now,
        batchTotal: 25,
      ),
    );
    expect(find.text('جارٍ النسخ'), findsOneWidget);
    expect(
      find.text('تم التحقّق من ١ من أصل ٢٥ في هذه الدفعة'),
      findsOneWidget,
    );
    expect(find.text('جارٍ استلام ملف: ٥٠%'), findsOneWidget);
    // `now` is local noon: 12:00 PM, «١٢:٠٠ م».
    expect(find.text('آخر بيانات وصلت: اليوم ١٢:٠٠ م'), findsOneWidget);
    expect(find.textContaining('آخر قائمة صور: '), findsOneWidget);
    expect(find.byType(LinearProgressIndicator), findsOneWidget);
  });

  testWidgets('corrupt files show the error chip while active', (tester) async {
    final progress = const TransferProgress(deviceId: 'd1').apply(
      const ServerEvent(type: ServerEventType.corrupt, deviceId: 'd1'),
      now,
    );
    await pump(
      tester,
      () => CoverageCardModel.from(
        device: device(
          const NoVerifiedBackup(remainingPhotos: 1, remainingVideos: 0),
        ),
        progress: progress,
        nowUtc: now,
        batchTotal: 1,
      ),
    );
    expect(find.text('وصلت بعض الملفات تالفة'), findsOneWidget);
    expect(find.text('١ ملف وصل تالفًا ويُعاد إرساله.'), findsOneWidget);
  });

  testWidgets('English is LTR with Latin digits', (tester) async {
    await pump(
      tester,
      () => CoverageCardModel.from(
        device: device(
          CoveredThrough(
            day: DateTime(2026, 11, 26),
            remainingPhotos: 17,
            remainingVideos: 0,
          ),
        ),
        progress: null,
        nowUtc: now,
        batchTotal: 17,
      ),
      language: 'en',
    );
    expect(
      find.text('Your photos up to Thursday are backed up and verified'),
      findsOneWidget,
    );
    expect(find.text('17'), findsOneWidget);
    final card = tester.element(find.byType(CoverageCard));
    expect(Directionality.of(card), TextDirection.ltr);
  });

  testWidgets('an old day is written as a date', (tester) async {
    await pump(
      tester,
      () => CoverageCardModel.from(
        device: device(
          CoveredThrough(
            day: DateTime(2026, 10, 3),
            remainingPhotos: 1,
            remainingVideos: 0,
          ),
        ),
        progress: null,
        nowUtc: now,
        batchTotal: 1,
      ),
    );
    expect(
      find.text('صورك حتى ٣ تشرين الأول محفوظة ومتحقَّق منها'),
      findsOneWidget,
    );
  });

  group('photo permission', () {
    CoverageCardModel allSafe(bool? limited) => CoverageCardModel.from(
      device: device(const AllSafe(), permissionLimited: limited),
      progress: null,
      nowUtc: now,
      batchTotal: 0,
    );

    testWidgets('unknown: never "all your photos"', (tester) async {
      await pump(tester, () => allSafe(null));
      expect(find.textContaining('جميع صورك'), findsNothing);
      expect(
        find.text('كل ما شاركه الهاتف محفوظ ومتحقَّق منه.'),
        findsOneWidget,
      );
      expect(find.text('سمح الهاتف بالوصول إلى بعض الصور فقط.'), findsNothing);
    });

    testWidgets('limited: shared-only headline plus the note', (tester) async {
      await pump(tester, () => allSafe(true));
      expect(find.textContaining('جميع صورك'), findsNothing);
      expect(
        find.text('كل ما شاركه الهاتف محفوظ ومتحقَّق منه.'),
        findsOneWidget,
      );
      expect(
        find.text('سمح الهاتف بالوصول إلى بعض الصور فقط.'),
        findsOneWidget,
      );
    });

    testWidgets('limited with gaps still shows the note', (tester) async {
      await pump(
        tester,
        () => CoverageCardModel.from(
          device: device(
            CoveredThrough(
              day: DateTime(2026, 11, 26),
              remainingPhotos: 2,
              remainingVideos: 0,
            ),
            permissionLimited: true,
          ),
          progress: null,
          nowUtc: now,
          batchTotal: 2,
        ),
      );
      expect(
        find.text('سمح الهاتف بالوصول إلى بعض الصور فقط.'),
        findsOneWidget,
      );
    });

    testWidgets('English copy', (tester) async {
      await pump(tester, () => allSafe(true), language: 'en');
      expect(
        find.text('Everything this phone shared is backed up and verified.'),
        findsOneWidget,
      );
      expect(
        find.text('The phone only shared some of its photos.'),
        findsOneWidget,
      );
    });
  });

  testWidgets('an empty list that arrived is "nothing shared yet"', (
    tester,
  ) async {
    await pump(
      tester,
      () => CoverageCardModel.from(
        device: device(const AllSafe(), items: 0),
        progress: null,
        nowUtc: now,
        batchTotal: 0,
      ),
    );
    expect(find.text('لم يشارك الهاتف أي صورة بعد.'), findsOneWidget);
    expect(find.byType(StatusChip), findsNothing);
    expect(find.byIcon(Icons.check_circle_outline_rounded), findsNothing);
  });
}
