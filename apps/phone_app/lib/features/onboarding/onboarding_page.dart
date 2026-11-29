import 'package:flutter/material.dart';
import 'package:get/get.dart';

import '/core/themes/memories_tokens.dart';
import '/core/utils/string_manager.dart';
import '/features/onboarding/onboarding_controller.dart';
import '/features/onboarding/widgets/qr_scanner_view.dart';
import '/features/widgets/brand_mark.dart';
import '/features/widgets/loading_card.dart';
import '/features/widgets/notice_banner.dart';
import '/features/widgets/status_chip.dart';

class OnboardingPage extends GetView<OnboardingController> {
  const OnboardingPage({super.key});

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: Text(StringManager.appName.tr)),
      body: SafeArea(
        child: Obx(
          () => switch (controller.step.value) {
            OnboardingStep.privacy => _Privacy(controller: controller),
            OnboardingStep.photos => _Photos(
              controller: controller,
              notAllowed: controller.photosNotAllowed.value,
            ),
            OnboardingStep.intro => _Intro(
              controller: controller,
              error: controller.errorMessage.value,
            ),
            OnboardingStep.scanning => _Scanning(
              controller: controller,
              error: controller.errorMessage.value,
            ),
            OnboardingStep.pairing => LoadingCard(
              message: StringManager.pairing.tr,
            ),
            OnboardingStep.paired => _Paired(
              controller: controller,
              laptopName: controller.laptopName.value,
            ),
          },
        ),
      ),
    );
  }
}

class _Privacy extends StatelessWidget {
  const _Privacy({required this.controller});

  final OnboardingController controller;

  @override
  Widget build(BuildContext context) {
    final tokens = context.tokens;
    final text = Theme.of(context).textTheme;
    return ListView(
      padding: EdgeInsetsDirectional.all(tokens.pagePadding),
      children: [
        const Align(
          alignment: AlignmentDirectional.centerStart,
          child: BrandMark(),
        ),
        SizedBox(height: tokens.sectionGap),
        Text(StringManager.privacyNoticeTitle.tr, style: text.headlineSmall),
        SizedBox(height: tokens.contentGap),
        Text(
          StringManager.privacyNoticeBody.tr,
          key: const ValueKey('privacy-notice'),
          style: text.bodyLarge,
        ),
        SizedBox(height: tokens.iconLabelGap),
        Align(
          alignment: AlignmentDirectional.centerStart,
          child: TextButton(
            key: const ValueKey('privacy-policy-link'),
            onPressed: controller.openPrivacyPolicy,
            child: Text(StringManager.readPrivacyPolicy.tr),
          ),
        ),
        SizedBox(height: tokens.sectionGap),
        FilledButton(
          key: const ValueKey('privacy-continue'),
          onPressed: controller.acceptPrivacy,
          child: Text(StringManager.continueLabel.tr),
        ),
      ],
    );
  }
}

class _Photos extends StatelessWidget {
  const _Photos({required this.controller, required this.notAllowed});

  final OnboardingController controller;
  final bool notAllowed;

  @override
  Widget build(BuildContext context) {
    final tokens = context.tokens;
    final text = Theme.of(context).textTheme;
    return ListView(
      key: const ValueKey('photos-step'),
      padding: EdgeInsetsDirectional.all(tokens.pagePadding),
      children: [
        Icon(
          Icons.photo_library_outlined,
          size: tokens.sectionGap * 2,
          color: Theme.of(context).colorScheme.primary,
        ),
        SizedBox(height: tokens.sectionGap),
        Text(StringManager.photosStepTitle.tr, style: text.headlineSmall),
        SizedBox(height: tokens.contentGap),
        Text(StringManager.photosStepBody.tr, style: text.bodyLarge),
        if (notAllowed) ...[
          SizedBox(height: tokens.contentGap),
          NoticeBanner(
            key: const ValueKey('photos-not-allowed'),
            text: StringManager.photosStepNotAll.tr,
            tone: CardTone.pending,
            actionLabel: StringManager.howToAllow.tr,
            onAction: controller.openPermissionGuide,
          ),
        ],
        SizedBox(height: tokens.sectionGap),
        FilledButton.icon(
          key: const ValueKey('allow-photos'),
          onPressed: controller.allowPhotos,
          icon: const Icon(Icons.check_rounded),
          label: Text(StringManager.photosStepAllow.tr),
        ),
        SizedBox(height: tokens.iconLabelGap),
        OutlinedButton(
          key: const ValueKey('photos-how'),
          onPressed: controller.openPermissionGuide,
          child: Text(StringManager.howToAllow.tr),
        ),
        SizedBox(height: tokens.iconLabelGap),
        TextButton(
          key: const ValueKey('photos-later'),
          onPressed: controller.skipPhotos,
          child: Text(StringManager.photosStepLater.tr),
        ),
      ],
    );
  }
}

class _Intro extends StatelessWidget {
  const _Intro({required this.controller, required this.error});

  final OnboardingController controller;
  final String? error;

  @override
  Widget build(BuildContext context) {
    final tokens = context.tokens;
    final text = Theme.of(context).textTheme;
    return ListView(
      padding: EdgeInsetsDirectional.all(tokens.pagePadding),
      children: [
        const Align(
          alignment: AlignmentDirectional.centerStart,
          child: BrandMark(),
        ),
        SizedBox(height: tokens.sectionGap),
        Text(StringManager.onboardingTitle.tr, style: text.headlineSmall),
        SizedBox(height: tokens.contentGap),
        Text(StringManager.onboardingBody.tr, style: text.bodyLarge),
        SizedBox(height: tokens.contentGap),
        Text(StringManager.onboardingStep.tr, style: text.bodyLarge),
        if (error != null) ...[
          SizedBox(height: tokens.contentGap),
          NoticeBanner(text: error!, tone: CardTone.failed),
        ],
        SizedBox(height: tokens.sectionGap),
        FilledButton.icon(
          key: const ValueKey('scan-button'),
          onPressed: controller.startScan,
          icon: const Icon(Icons.qr_code_scanner_rounded),
          label: Text(StringManager.scanQr.tr),
        ),
      ],
    );
  }
}

class _Scanning extends StatelessWidget {
  const _Scanning({required this.controller, required this.error});

  final OnboardingController controller;
  final String? error;

  @override
  Widget build(BuildContext context) {
    final tokens = context.tokens;
    return Padding(
      padding: EdgeInsetsDirectional.all(tokens.pagePadding),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text(
            StringManager.scanHint.tr,
            style: Theme.of(context).textTheme.bodyLarge,
          ),
          SizedBox(height: tokens.contentGap),
          if (error != null) ...[
            NoticeBanner(text: error!, tone: CardTone.failed),
            SizedBox(height: tokens.contentGap),
          ],
          Expanded(
            child: ClipRRect(
              borderRadius: BorderRadius.circular(tokens.radiusCard),
              child: QrScannerView(onCode: controller.onCodeScanned),
            ),
          ),
          SizedBox(height: tokens.contentGap),
          OutlinedButton(
            onPressed: controller.cancelScan,
            child: Text(StringManager.cancel.tr),
          ),
        ],
      ),
    );
  }
}

class _Paired extends StatelessWidget {
  const _Paired({required this.controller, required this.laptopName});

  final OnboardingController controller;
  final String laptopName;

  @override
  Widget build(BuildContext context) {
    final tokens = context.tokens;
    final text = Theme.of(context).textTheme;
    return ListView(
      padding: EdgeInsetsDirectional.all(tokens.pagePadding),
      children: [
        Align(
          alignment: AlignmentDirectional.centerStart,
          child: StatusChip(
            label: StringManager.pairedTitle.trParams({'name': laptopName}),
            tone: CardTone.verified,
          ),
        ),
        SizedBox(height: tokens.sectionGap),
        Text(StringManager.pairedQuestion.tr, style: text.titleMedium),
        SizedBox(height: tokens.contentGap),
        FilledButton(
          key: const ValueKey('choose-backup'),
          onPressed: controller.chooseBackup,
          child: Text(StringManager.chooseBackup.tr),
        ),
        SizedBox(height: tokens.contentGap),
        OutlinedButton(
          key: const ValueKey('choose-restore'),
          onPressed: controller.chooseRestore,
          child: Text(StringManager.chooseRestore.tr),
        ),
      ],
    );
  }
}
