import 'package:flutter/material.dart';
import 'package:get/get.dart';

import 'package:laptop_app/core/themes/memories_tokens.dart';
import 'package:laptop_app/core/utils/string_manager.dart';
import 'package:laptop_app/features/devices/devices_page.dart';
import 'package:laptop_app/features/gallery/gallery_page.dart';
import 'package:laptop_app/features/home/home_page.dart';
import 'package:laptop_app/features/settings/settings_page.dart';
import 'package:laptop_app/features/shell/shell_controller.dart';
import 'package:laptop_app/features/widgets/brand_logo.dart';

/// Home, files, devices and settings behind a navigation rail (start side: right in Arabic).
class ShellPage extends GetView<ShellController> {
  const ShellPage({super.key});

  @override
  Widget build(BuildContext context) {
    final tokens = context.tokens;
    final theme = Theme.of(context);
    return Scaffold(
      body: SafeArea(
        child: Row(
          children: [
            Obx(
              () => NavigationRail(
                backgroundColor: theme.colorScheme.surfaceContainer,
                selectedIndex: controller.tabIndex.value,
                onDestinationSelected: controller.selectTab,
                labelType: NavigationRailLabelType.all,
                leading: Padding(
                  padding: EdgeInsetsDirectional.symmetric(
                    vertical: tokens.contentGap,
                  ),
                  child: const BrandLogo(height: 40),
                ),
                destinations: [
                  NavigationRailDestination(
                    icon: const Icon(Icons.home_outlined),
                    selectedIcon: const Icon(Icons.home_rounded),
                    label: Text(StringManager.navHome.tr),
                  ),
                  NavigationRailDestination(
                    icon: const Icon(Icons.photo_library_outlined),
                    selectedIcon: const Icon(Icons.photo_library_rounded),
                    label: Text(StringManager.navGallery.tr),
                  ),
                  NavigationRailDestination(
                    icon: const Icon(Icons.devices_outlined),
                    selectedIcon: const Icon(Icons.devices_rounded),
                    label: Text(StringManager.navDevices.tr),
                  ),
                  NavigationRailDestination(
                    icon: const Icon(Icons.settings_outlined),
                    selectedIcon: const Icon(Icons.settings_rounded),
                    label: Text(StringManager.navSettings.tr),
                  ),
                ],
              ),
            ),
            Expanded(
              child: Obx(
                () => IndexedStack(
                  index: controller.tabIndex.value,
                  children: const [
                    HomePage(),
                    GalleryPage(),
                    DevicesPage(),
                    SettingsPage(),
                  ],
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}
