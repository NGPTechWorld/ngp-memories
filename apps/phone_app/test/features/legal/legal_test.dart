import 'package:flutter/material.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:flutter_markdown/flutter_markdown.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:get/get.dart';
import 'package:phone_app/core/routes/app_routes.dart';
import 'package:phone_app/core/themes/theme_manager.dart';
import 'package:phone_app/core/translations/app_translation.dart';
import 'package:phone_app/data/enums/loading_state_enum.dart';
import 'package:phone_app/data/repos/app_info_repository.dart';
import 'package:phone_app/features/legal/legal_controller.dart';
import 'package:phone_app/features/legal/legal_page.dart';
import 'package:phone_app/features/onboarding/onboarding_controller.dart';
import 'package:phone_app/features/settings/settings_controller.dart';

import '../../support/feature_fakes.dart';

void main() {
  late FeatureFakes fakes;

  setUpAll(loadTranslations);
  setUp(() {
    Get.testMode = true;
    AppTranslations.activate('ar');
    fakes = FeatureFakes();
  });
  tearDown(Get.reset);

  group('LegalController', () {
    test('loads the document in the app language', () async {
      final controller = LegalController(document: LegalDocument.terms);
      await controller.load();
      expect(controller.state.value, LoadingState.doneWithData);
      expect(controller.markdown.value, contains('terms:ar'));
      expect(controller.title, 'شروط الاستخدام');
    });

    test('a failed read is an error with retry', () async {
      fakes.appInfo.legalFails = true;
      final controller = LegalController(document: LegalDocument.privacy);
      await controller.load();
      expect(controller.state.value, LoadingState.hasError);
      fakes.appInfo.legalFails = false;
      await controller.load();
      expect(controller.markdown.value, contains('privacy:ar'));
    });
  });

  group('Settings about', () {
    test('version in Arabic digits, app name and contact email', () async {
      final controller = SettingsController(isIOS: false);
      await controller.loadVersion();
      expect(controller.versionLabel.value, 'الإصدار ١.٠.٠');
      expect(controller.aboutTitle, 'NGP Memories');
      expect(controller.contactEmail, 'info@ngptechworld.com');
    });

    testWidgets('legal rows open the legal page', (tester) async {
      await pumpRouter(tester);
      final controller = SettingsController(isIOS: false);
      controller.openLegal(LegalDocument.privacy);
      await tester.pumpAndSettle();
      expect(Get.currentRoute, AppRoutes.legalRoute);
      expect(Get.arguments, LegalDocument.privacy);
    });
  });

  group('Onboarding privacy notice', () {
    test('first launch starts on the notice, then remembers it', () async {
      final controller = OnboardingController();
      controller.onInit();
      expect(controller.step.value, OnboardingStep.privacy);
      await controller.acceptPrivacy();
      expect(controller.step.value, OnboardingStep.intro);
      expect(fakes.appInfo.privacyNoticeSeen, isTrue);

      final again = OnboardingController()..onInit();
      expect(again.step.value, OnboardingStep.intro);
    });

    testWidgets('the notice links to the policy', (tester) async {
      await pumpRouter(tester);
      OnboardingController().openPrivacyPolicy();
      await tester.pumpAndSettle();
      expect(Get.currentRoute, AppRoutes.legalRoute);
      expect(Get.arguments, LegalDocument.privacy);
    });
  });

  group('LegalPage (RTL)', () {
    testWidgets('scrolls, selectable, right to left', (tester) async {
      fakes.appInfo.text = '# سياسة الخصوصية\n\n${'سطر طويل.\n\n' * 80}آخر سطر';
      Get.put(LegalController(document: LegalDocument.privacy));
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
          home: const LegalPage(),
        ),
      );
      await tester.pumpAndSettle();
      final body = find.byType(Markdown);
      expect(body, findsOneWidget);
      expect(tester.widget<Markdown>(body).selectable, isTrue);
      expect(Directionality.of(tester.element(body)), TextDirection.rtl);
      expect(find.text('سياسة الخصوصية'), findsWidgets);
      await tester.dragUntilVisible(
        find.textContaining('آخر سطر', findRichText: true),
        body,
        const Offset(0, -300),
      );
      expect(
        find.textContaining('آخر سطر', findRichText: true),
        findsOneWidget,
      );
    });

    testWidgets('error state offers retry', (tester) async {
      fakes.appInfo.legalFails = true;
      Get.put(LegalController(document: LegalDocument.terms));
      await tester.pumpWidget(
        GetMaterialApp(
          translations: AppTranslations(),
          locale: const Locale('ar'),
          theme: ThemeManager.light('ar'),
          home: const LegalPage(),
        ),
      );
      await tester.pumpAndSettle();
      expect(find.text('أعد المحاولة'), findsOneWidget);
    });
  });
}
