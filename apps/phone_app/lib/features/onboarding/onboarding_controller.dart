import 'dart:async';

import 'package:flutter/widgets.dart';
import 'package:get/get.dart';

import '/core/routes/app_routes.dart';
import '/core/services/gallery/gallery_service.dart';
import '/core/services/settings/app_settings_service.dart';
import '/data/models/app_failure.dart';
import '/data/repos/app_info_repository.dart';
import '/data/repos/pairing_repository.dart';
import '/features/widgets/permission_guide_sheet.dart';

enum OnboardingStep {
  /// First launch only: the short privacy notice, before pairing.
  privacy,

  /// The app cannot see every photo yet: ask with the system dialog before pairing.
  photos,
  intro,
  scanning,
  pairing,
  paired,
}

class OnboardingController extends GetxController with WidgetsBindingObserver {
  final PairingRepository _pairing = Get.find<PairingRepository>();
  final AppInfoRepository _appInfo = Get.find<AppInfoRepository>();
  final GalleryService _gallery = Get.find<GalleryService>();
  final AppSettingsService _settings = Get.find<AppSettingsService>();

  final Rx<OnboardingStep> step = OnboardingStep.intro.obs;
  final RxnString errorMessage = RxnString();
  final RxString laptopName = ''.obs;

  /// The dialog was answered but not with every photo: the page offers the settings guide.
  final RxBool photosNotAllowed = false.obs;

  @override
  void onInit() {
    super.onInit();
    WidgetsBinding.instance.addObserver(this);
    // Sent here by a re-pair: say why.
    final reason = Get.arguments;
    if (reason is String) errorMessage.value = reason;
    if (!_appInfo.privacyNoticeSeen) {
      step.value = OnboardingStep.privacy;
    } else {
      unawaited(_askPhotosIfNeeded());
    }
  }

  Future<void> acceptPrivacy() async {
    await _appInfo.markPrivacyNoticeSeen();
    await _askPhotosIfNeeded();
  }

  /// Shows the photos step only when the app cannot see every photo yet.
  Future<void> _askPhotosIfNeeded() async {
    final access = await _gallery.access();
    if (access == GalleryAccess.full) {
      if (step.value == OnboardingStep.privacy) {
        step.value = OnboardingStep.intro;
      }
      return;
    }
    // A scan already started meanwhile: do not pull the user back.
    if (step.value == OnboardingStep.privacy ||
        step.value == OnboardingStep.intro) {
      step.value = OnboardingStep.photos;
    }
  }

  /// The system dialog, right away. Every photo: on to pairing; otherwise the guide is offered.
  Future<void> allowPhotos() async {
    await _appInfo.markGalleryAccessAsked();
    final access = await _gallery.requestAccess();
    if (access == GalleryAccess.full) {
      photosNotAllowed.value = false;
      step.value = OnboardingStep.intro;
      return;
    }
    photosNotAllowed.value = true;
  }

  /// Back from the phone's settings: move on by itself once every photo is allowed.
  Future<void> recheckPhotos() async {
    if (step.value != OnboardingStep.photos) return;
    if (await _gallery.access() == GalleryAccess.full) {
      photosNotAllowed.value = false;
      step.value = OnboardingStep.intro;
    }
  }

  void skipPhotos() => step.value = OnboardingStep.intro;

  Future<void> openPermissionGuide() =>
      showPermissionGuide(languageCode: _settings.languageCode.value);

  void openPrivacyPolicy() =>
      Get.toNamed(AppRoutes.legalRoute, arguments: LegalDocument.privacy);

  void startScan() {
    errorMessage.value = null;
    step.value = OnboardingStep.scanning;
  }

  void cancelScan() => step.value = OnboardingStep.intro;

  /// Called by the scanner for every code it sees; only the first one while scanning counts.
  Future<void> onCodeScanned(String? raw) async {
    if (step.value != OnboardingStep.scanning || raw == null || raw.isEmpty) {
      return;
    }
    step.value = OnboardingStep.pairing;
    final result = await _pairing.pairWithCode(raw);
    if (!result.success) {
      errorMessage.value = result.getErrorMessage();
      // A wrong code: keep the camera open for the right one.
      step.value = result.failure!.kind == FailureKind.invalidQr
          ? OnboardingStep.scanning
          : OnboardingStep.intro;
      return;
    }
    errorMessage.value = null;
    laptopName.value = result.data!.laptopName;
    step.value = OnboardingStep.paired;
  }

  void chooseBackup() => Get.offAllNamed(AppRoutes.homeRoute);

  void chooseRestore() => Get.offAllNamed(AppRoutes.restoreRoute);

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed) unawaited(recheckPhotos());
  }

  @override
  void onClose() {
    WidgetsBinding.instance.removeObserver(this);
    super.onClose();
  }
}
