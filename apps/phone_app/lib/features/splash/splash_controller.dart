import 'package:get/get.dart';

import '/core/routes/app_routes.dart';
import '/core/services/background/background_texts.dart';
import '/data/repos/pairing_repository.dart';

class SplashController extends GetxController {
  final PairingRepository _pairing = Get.find<PairingRepository>();

  @override
  void onReady() {
    super.onReady();
    route();
  }

  /// Paired phones go home; others start with pairing. Also re-syncs the OS schedule (and the
  /// iOS reminder) with the saved settings, in the current language.
  Future<void> route() async {
    await applySavedSchedule(atStartup: true);
    Get.offAllNamed(
      _pairing.current == null
          ? AppRoutes.onboardingRoute
          : AppRoutes.homeRoute,
    );
  }
}
