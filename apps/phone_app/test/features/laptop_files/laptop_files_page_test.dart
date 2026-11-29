import 'package:flutter/material.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:get/get.dart';
import 'package:memories_core/memories_core.dart';
import 'package:phone_app/core/services/gallery/gallery_service.dart';
import 'package:phone_app/core/themes/theme_manager.dart';
import 'package:phone_app/core/translations/app_translation.dart';
import 'package:phone_app/data/entity/laptop_file_entity.dart';
import 'package:phone_app/data/models/app_failure.dart';
import 'package:phone_app/data/models/app_response.dart';
import 'package:phone_app/data/repos/laptop_files_repository.dart';
import 'package:phone_app/features/laptop_files/laptop_files_controller.dart';
import 'package:phone_app/features/laptop_files/laptop_files_page.dart';

import '../../support/feature_fakes.dart';
import '../../support/laptop_files_fakes.dart';

void main() {
  late FakeLaptopFilesRepository repo;

  setUpAll(loadTranslations);
  setUp(() {
    Get.testMode = true;
    AppTranslations.activate('ar');
    FeatureFakes();
    repo = FakeLaptopFilesRepository();
    Get.put<LaptopFilesRepository>(repo);
  });
  tearDown(Get.reset);

  Future<void> pump(WidgetTester tester) async {
    Get.put(LaptopFilesController());
    await tester.pumpWidget(
      GetMaterialApp(
        translations: AppTranslations(),
        locale: const Locale('ar'),
        supportedLocales: AppTranslations.supportedLocales,
        localizationsDelegates: const [
          GlobalMaterialLocalizations.delegate,
          GlobalWidgetsLocalizations.delegate,
          GlobalCupertinoLocalizations.delegate,
        ],
        theme: ThemeManager.light('ar'),
        home: const LaptopFilesPage(),
      ),
    );
    await tester.pumpAndSettle();
  }

  testWidgets('RTL list by month with chips, filters and search', (
    tester,
  ) async {
    repo.next = AppResponse.ok(
      LaptopFilesEntity(
        access: GalleryAccess.full,
        files: [
          laptopFile('p1', filename: 'IMG_beach.jpg'),
          laptopFile(
            'v1',
            type: MediaType.video,
            status: LaptopFileStatus.pending,
          ),
          laptopFile(
            'gone',
            status: LaptopFileStatus.laptopOnly,
            takenAt: DateTime.utc(2026, 9, 5, 9),
          ),
        ],
      ),
    );
    await pump(tester);

    final row = find.byKey(const ValueKey('file-p1'));
    expect(row, findsOneWidget);
    expect(Directionality.of(tester.element(row)), TextDirection.rtl);
    expect(find.text('محفوظ ومتحقَّق منه'), findsOneWidget);
    expect(find.text('على الحاسوب فقط'), findsOneWidget);
    // "بانتظار النسخ" is both the pending chip and the pending filter.
    expect(find.text('بانتظار النسخ'), findsNWidgets(2));
    // A laptop-only file gets the placeholder, never a downloaded thumbnail.
    expect(repo.thumbnailsAsked, isNot(contains('gone')));
    expect(
      find.descendant(
        of: find.byKey(const ValueKey('file-gone')),
        matching: find.byIcon(Icons.laptop_outlined),
      ),
      findsOneWidget,
    );

    // RTL: the thumbnail sits on the right of the file name.
    final thumb = tester.getCenter(
      find.descendant(of: row, matching: find.byType(ClipRRect)),
    );
    final name = tester.getCenter(find.text('IMG_beach.jpg'));
    expect(thumb.dx, greaterThan(name.dx));

    await tester.tap(find.byKey(const ValueKey('filter-videos')));
    await tester.pumpAndSettle();
    expect(find.byKey(const ValueKey('file-p1')), findsNothing);
    expect(find.byKey(const ValueKey('file-v1')), findsOneWidget);

    await tester.tap(find.byKey(const ValueKey('filter-all')));
    await tester.enterText(find.byKey(const ValueKey('files-search')), 'zzz');
    await tester.pumpAndSettle();
    expect(find.text('لم نعثر على ملفات تطابق البحث.'), findsOneWidget);
  });

  testWidgets('laptop not found: brand copy and retry', (tester) async {
    repo.next = const AppResponse.fail(AppFailure(FailureKind.laptopNotFound));
    await pump(tester);
    expect(find.textContaining('لم نعثر على الحاسوب'), findsOneWidget);
    repo.next = AppResponse.ok(
      LaptopFilesEntity(files: [laptopFile('p1')], access: GalleryAccess.full),
    );
    await tester.tap(find.text('أعد المحاولة'));
    await tester.pumpAndSettle();
    expect(find.byKey(const ValueKey('file-p1')), findsOneWidget);
  });

  testWidgets('empty state', (tester) async {
    await pump(tester);
    expect(
      find.text('لا توجد بعد ملفات من هذا الهاتف على الحاسوب.'),
      findsOneWidget,
    );
  });
}
