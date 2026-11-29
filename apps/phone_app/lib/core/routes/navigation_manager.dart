import 'package:get/get.dart';

import '/core/routes/app_routes.dart';
import '/features/albums/albums_controller.dart';
import '/features/albums/albums_page.dart';
import '/features/home/home_controller.dart';
import '/features/home/home_page.dart';
import '/features/laptop_files/laptop_files_controller.dart';
import '/features/laptop_files/laptop_files_page.dart';
import '/features/legal/legal_controller.dart';
import '/features/legal/legal_page.dart';
import '/features/onboarding/onboarding_controller.dart';
import '/features/onboarding/onboarding_page.dart';
import '/features/restore/restore_controller.dart';
import '/features/restore/restore_page.dart';
import '/features/settings/settings_controller.dart';
import '/features/settings/settings_page.dart';
import '/features/splash/splash_controller.dart';
import '/features/splash/splash_page.dart';

/// Maps every route to its page and its (lazy) controller binding.
abstract class NavigationManager {
  static final getPages = [
    GetPage(
      name: AppRoutes.splashRoute,
      page: () => const SplashPage(),
      binding: BindingsBuilder.put(() => SplashController()),
    ),
    GetPage(
      name: AppRoutes.onboardingRoute,
      page: () => const OnboardingPage(),
      binding: BindingsBuilder.put(() => OnboardingController()),
    ),
    GetPage(
      name: AppRoutes.homeRoute,
      page: () => const HomePage(),
      binding: BindingsBuilder.put(() => HomeController()),
    ),
    GetPage(
      name: AppRoutes.restoreRoute,
      page: () => const RestorePage(),
      binding: BindingsBuilder.put(() => RestoreController()),
    ),
    GetPage(
      name: AppRoutes.settingsRoute,
      page: () => const SettingsPage(),
      binding: BindingsBuilder.put(() => SettingsController()),
    ),
    GetPage(
      name: AppRoutes.laptopFilesRoute,
      page: () => const LaptopFilesPage(),
      binding: BindingsBuilder.put(() => LaptopFilesController()),
    ),
    GetPage(
      name: AppRoutes.legalRoute,
      page: () => const LegalPage(),
      binding: BindingsBuilder.put(() => LegalController()),
    ),
    GetPage(
      name: AppRoutes.albumsRoute,
      page: () => const AlbumsPage(),
      binding: BindingsBuilder.put(() => AlbumsController()),
    ),
  ];
}
