import 'dart:convert';
import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:get/get.dart';
import 'package:laptop_app/core/routes/app_routes.dart';
import 'package:laptop_app/core/themes/theme_manager.dart';
import 'package:laptop_app/core/translations/app_translation.dart';
import 'package:laptop_app/core/utils/app_info.dart';
import 'package:laptop_app/data/enums/legal_document.dart';
import 'package:laptop_app/data/repos/legal_repository.dart';
import 'package:laptop_app/features/legal/legal_controller.dart';
import 'package:laptop_app/features/legal/legal_page.dart';
import 'package:laptop_app/features/settings/settings_controller.dart';
import 'package:laptop_app/features/settings/settings_page.dart';
import 'package:laptop_app/features/widgets/markdown_view.dart';

import '../support/fakes.dart';

Map<String, String> _lang(String code) => Map<String, String>.from(
  jsonDecode(File('assets/lang/$code.json').readAsStringSync()) as Map,
);

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  final translations = AppTranslations({'ar': _lang('ar'), 'en': _lang('en')});

  group('assets', () {
    test(
      'every document exists in both languages, starting with a heading',
      () async {
        for (final document in LegalDocument.values) {
          for (final language in ['ar', 'en']) {
            final text = await rootBundle.loadString(
              LegalDocument.assetPath(document, language),
            );
            expect(
              text.trimLeft(),
              startsWith('# '),
              reason: '$document $language',
            );
          }
        }
      },
    );

    test(
      'ImpLegalRepository picks the language and falls back to Arabic',
      () async {
        final repository = ImpLegalRepository(bundle: rootBundle);
        final ar = await repository.load(LegalDocument.privacy, 'ar');
        final en = await repository.load(LegalDocument.terms, 'en');
        final other = await repository.load(LegalDocument.privacy, 'fr');
        expect(ar.data, contains('سياسة الخصوصية'));
        expect(en.data, contains('Terms of Use'));
        expect(other.data, ar.data);
      },
    );
  });

  test('AppInfo.version is the pubspec version', () {
    final pubspec = File('pubspec.yaml').readAsStringSync();
    final version = RegExp(
      r'^version:\s*([^+\s]+)',
      multiLine: true,
    ).firstMatch(pubspec)![1];
    expect(AppInfo.version, version);
    expect(AppInfo.name, 'NGP Memories');
    expect(AppInfo.contactEmail, 'info@ngptechworld.com');
  });

  group('MarkdownBlock.parse', () {
    test('headings, paragraphs joined across lines, bullets', () {
      final blocks = MarkdownBlock.parse(
        '# Title\n\nFirst line\nsecond line.\n\n## Part\n- one\n* two\n\n### Small\nEnd',
      );
      expect(blocks.map((b) => (b.kind, b.text)), [
        (MarkdownBlockKind.heading1, 'Title'),
        (MarkdownBlockKind.paragraph, 'First line second line.'),
        (MarkdownBlockKind.heading2, 'Part'),
        (MarkdownBlockKind.bullet, 'one'),
        (MarkdownBlockKind.bullet, 'two'),
        (MarkdownBlockKind.heading3, 'Small'),
        (MarkdownBlockKind.paragraph, 'End'),
      ]);
    });

    test('empty text has no blocks', () {
      expect(MarkdownBlock.parse('  \n\n'), isEmpty);
    });
  });

  group('screens', () {
    late Fakes fakes;
    late FakeLegalRepository legal;

    setUp(() async {
      fakes = registerFakes();
      await fakes.server.start(testSettings);
      legal = FakeLegalRepository();
      Get.put<LegalRepository>(legal);
    });
    tearDown(Get.reset);

    Future<void> pump(WidgetTester tester, Widget page) async {
      tester.view.physicalSize = const Size(1280, 1400);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);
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
          home: page,
        ),
      );
      await tester.pumpAndSettle();
    }

    test('the controller loads the document in the current language and '
        'follows a language change', () async {
      final controller = LegalController(LegalDocument.terms)..onInit();
      await pumpEventQueue();
      expect(legal.requests.last, (LegalDocument.terms, 'ar'));
      expect(controller.text.value, '# terms ar');
      await fakes.language.apply('en');
      await pumpEventQueue();
      expect(legal.requests.last, (LegalDocument.terms, 'en'));
      controller.onClose();
    });

    testWidgets('the legal page is scrollable, selectable and RTL', (
      tester,
    ) async {
      legal.texts[(LegalDocument.privacy, 'ar')] =
          '# سياسة الخصوصية\n\nنص تجريبي.';
      Get.put(LegalController(LegalDocument.privacy));
      await pump(tester, const LegalPage());
      expect(tester.takeException(), isNull);
      expect(find.text('سياسة الخصوصية'), findsWidgets);
      expect(find.text('نص تجريبي.'), findsOneWidget);
      expect(find.byType(SelectionArea), findsOneWidget);
      expect(find.byType(Scrollable), findsWidgets);
      expect(
        Directionality.of(tester.element(find.text('نص تجريبي.'))),
        TextDirection.rtl,
      );
    });

    testWidgets('settings: legal entries open their page; About shows the '
        'app, version and contact only', (tester) async {
      final controller = Get.put(SettingsController());
      await pump(tester, const Scaffold(body: SettingsPage()));
      expect(find.text('سياسة الخصوصية'), findsOneWidget);
      expect(find.text('شروط الاستخدام'), findsOneWidget);
      expect(find.text('NGP Memories'), findsOneWidget);
      expect(find.textContaining('info@ngptechworld.com'), findsOneWidget);
      expect(find.textContaining('١.٠.١'), findsOneWidget);
      expect(find.textContaining('TechWorld'), findsNothing);

      await tester.tap(find.text('شروط الاستخدام'));
      await tester.pumpAndSettle();
      expect(fakes.navigator.visits.last, (
        AppRoutes.legalRoute,
        LegalDocument.terms,
      ));
      controller.onClose();
    });
  });
}
