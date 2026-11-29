import 'package:flutter/material.dart';
import 'package:get/get.dart';

import '/core/services/device/device_profile_service.dart';
import '/core/services/gallery/gallery_service.dart';
import '/core/themes/memories_tokens.dart';
import '/core/utils/helper/format_helper.dart';
import '/core/utils/helper/permission_guide.dart';
import '/core/utils/string_manager.dart';
import '/features/widgets/notice_banner.dart';
import '/features/widgets/status_chip.dart';

/// Opens the "allow all photos" guide for this phone, from any screen.
Future<void> showPermissionGuide({required String languageCode}) async {
  final family = await Get.find<DeviceProfileService>().guideFamily();
  await Get.bottomSheet<void>(
    PermissionGuideSheet(
      steps: permissionGuideSteps(family),
      showSearchHint: family != PermissionGuideFamily.ios,
      languageCode: languageCode,
      onOpenSettings: Get.find<GalleryService>().openSettings,
    ),
    isScrollControlled: true,
    backgroundColor: Get.theme.colorScheme.surface,
  );
}

/// Numbered steps to "allow all photos and videos" in the phone's settings, for phones where the
/// system dialog no longer shows (denied twice, or "selected photos" chosen).
class PermissionGuideSheet extends StatelessWidget {
  const PermissionGuideSheet({
    required this.steps,
    required this.onOpenSettings,
    required this.languageCode,
    this.showSearchHint = true,
    super.key,
  });

  /// Translation keys, in order.
  final List<String> steps;
  final Future<void> Function() onOpenSettings;
  final String languageCode;
  final bool showSearchHint;

  @override
  Widget build(BuildContext context) {
    final tokens = context.tokens;
    final text = Theme.of(context).textTheme;
    return SafeArea(
      child: SingleChildScrollView(
        padding: EdgeInsetsDirectional.all(tokens.pagePadding),
        child: Column(
          key: const ValueKey('permission-guide'),
          crossAxisAlignment: CrossAxisAlignment.stretch,
          mainAxisSize: MainAxisSize.min,
          children: [
            Text(StringManager.guideTitle.tr, style: text.titleLarge),
            SizedBox(height: tokens.contentGap),
            Text(StringManager.guideIntro.tr, style: text.bodyLarge),
            SizedBox(height: tokens.contentGap),
            for (var i = 0; i < steps.length; i++)
              Padding(
                padding: EdgeInsetsDirectional.only(
                  bottom: tokens.iconLabelGap,
                ),
                child: Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    SizedBox(
                      width: tokens.sectionGap,
                      child: Text(
                        '${formatCount(i + 1, languageCode)}.',
                        style: text.bodyLarge,
                      ),
                    ),
                    Expanded(child: Text(steps[i].tr, style: text.bodyLarge)),
                  ],
                ),
              ),
            SizedBox(height: tokens.iconLabelGap),
            NoticeBanner(
              text: StringManager.guideAvoidSelected.tr,
              tone: CardTone.pending,
            ),
            if (showSearchHint) ...[
              SizedBox(height: tokens.iconLabelGap),
              Text(StringManager.guideSearchHint.tr, style: text.bodyMedium),
            ],
            SizedBox(height: tokens.sectionGap),
            FilledButton.icon(
              key: const ValueKey('guide-open-settings'),
              onPressed: onOpenSettings,
              icon: const Icon(Icons.settings_outlined),
              label: Text(StringManager.openSettings.tr),
            ),
          ],
        ),
      ),
    );
  }
}
