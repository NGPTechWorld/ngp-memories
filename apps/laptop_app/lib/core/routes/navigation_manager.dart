import 'package:get/get.dart';

import 'package:laptop_app/core/routes/app_routes.dart';
import 'package:laptop_app/features/devices/devices_controller.dart';
import 'package:laptop_app/features/first_run/first_run_controller.dart';
import 'package:laptop_app/features/first_run/first_run_page.dart';
import 'package:laptop_app/data/enums/legal_document.dart';
import 'package:laptop_app/features/gallery/gallery_controller.dart';
import 'package:laptop_app/features/home/home_controller.dart';
import 'package:laptop_app/features/legal/legal_controller.dart';
import 'package:laptop_app/features/legal/legal_page.dart';
import 'package:laptop_app/features/settings/settings_controller.dart';
import 'package:laptop_app/features/shell/shell_controller.dart';
import 'package:laptop_app/features/shell/shell_page.dart';
import 'package:laptop_app/features/splash/splash_controller.dart';
import 'package:laptop_app/features/splash/splash_page.dart';

/// Every route with its page and its (lazy) controller binding.
abstract final class NavigationManager {
  static final List<GetPage<dynamic>> getPages = [
    GetPage(
      name: AppRoutes.splashRoute,
      page: () => const SplashPage(),
      binding: BindingsBuilder.put(SplashController.new),
    ),
    GetPage(
      name: AppRoutes.firstRunRoute,
      page: () => const FirstRunPage(),
      binding: BindingsBuilder.put(FirstRunController.new),
    ),
    GetPage(
      name: AppRoutes.shellRoute,
      page: () => const ShellPage(),
      binding: BindingsBuilder(() {
        Get.put(ShellController());
        Get.put(HomeController());
        Get.put(GalleryController());
        Get.put(DevicesController());
        Get.put(SettingsController());
      }),
    ),
    GetPage(
      name: AppRoutes.legalRoute,
      page: () => const LegalPage(),
      binding: BindingsBuilder(() {
        final document = Get.arguments is LegalDocument
            ? Get.arguments as LegalDocument
            : LegalDocument.privacy;
        Get.put(LegalController(document));
      }),
    ),
  ];
}
