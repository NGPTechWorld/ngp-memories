import 'package:flutter/material.dart';
import 'package:get/get.dart';

import 'package:laptop_app/core/themes/memories_tokens.dart';
import 'package:laptop_app/core/utils/app_info.dart';
import 'package:laptop_app/core/utils/formatters.dart';
import 'package:laptop_app/core/utils/string_manager.dart';
import 'package:laptop_app/data/enums/legal_document.dart';
import 'package:laptop_app/features/legal/legal_page.dart';
import 'package:laptop_app/features/settings/settings_controller.dart';
import 'package:laptop_app/features/widgets/settings_fields.dart';
import 'package:laptop_app/features/widgets/state_views.dart';
import 'package:laptop_app/features/widgets/status_chip.dart';

class SettingsPage extends GetView<SettingsController> {
  const SettingsPage({super.key});

  @override
  Widget build(BuildContext context) {
    final tokens = context.tokens;
    final theme = Theme.of(context);
    final muted = theme.textTheme.bodySmall?.copyWith(
      color: theme.colorScheme.onSurfaceVariant,
    );
    return MessageListener(
      message: controller.message,
      child: SingleChildScrollView(
        padding: EdgeInsetsDirectional.all(tokens.pageDesktop),
        child: Align(
          alignment: AlignmentDirectional.topStart,
          child: ConstrainedBox(
            constraints: BoxConstraints(maxWidth: tokens.contentMaxWidth * 0.7),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Text(
                  StringManager.settingsTitle.tr,
                  style: theme.textTheme.headlineSmall,
                ),
                SizedBox(height: tokens.sectionGap),
                Card(
                  child: Padding(
                    padding: EdgeInsetsDirectional.all(tokens.cardPadding),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        SettingsFields(form: controller),
                        Obx(
                          () => controller.isFolderChanged
                              ? Padding(
                                  padding: EdgeInsetsDirectional.only(
                                    top: tokens.contentGap,
                                  ),
                                  child: StatusBanner(
                                    kind: StatusKind.pending,
                                    message:
                                        StringManager.settingsFolderWarning.tr,
                                  ),
                                )
                              : const SizedBox.shrink(),
                        ),
                        SizedBox(height: tokens.sectionGap),
                        Text(
                          StringManager.settingsLanguage.tr,
                          style: theme.textTheme.labelLarge,
                        ),
                        SizedBox(height: tokens.spacingXs),
                        Obx(
                          () => SegmentedButton<String>(
                            segments: [
                              ButtonSegment(
                                value: 'ar',
                                label: Text(StringManager.languageArabic.tr),
                              ),
                              ButtonSegment(
                                value: 'en',
                                label: Text(StringManager.languageEnglish.tr),
                              ),
                            ],
                            selected: {controller.languageCode.value},
                            onSelectionChanged: (selection) =>
                                controller.selectLanguage(selection.first),
                          ),
                        ),
                        SizedBox(height: tokens.sectionGap),
                        Text(
                          StringManager.settingsRestartNote.tr,
                          style: muted,
                        ),
                        Obx(() {
                          final failure = controller.failure.value;
                          if (failure == null) return const SizedBox.shrink();
                          return Padding(
                            padding: EdgeInsetsDirectional.only(
                              top: tokens.contentGap,
                            ),
                            child: StatusBanner(
                              kind: StatusKind.error,
                              message: [
                                failure.messageKey.tr,
                                if (failure.detail != null) failure.detail!,
                                if (controller.rollbackFailed.value)
                                  StringManager.settingsRollbackFailed.tr,
                              ].join('\n'),
                            ),
                          );
                        }),
                        SizedBox(height: tokens.contentGap),
                        Align(
                          alignment: AlignmentDirectional.centerEnd,
                          child: Obx(
                            () => FilledButton.icon(
                              onPressed: controller.isSaving.value
                                  ? null
                                  : controller.save,
                              icon: const Icon(Icons.save_outlined),
                              label: Text(StringManager.actionSave.tr),
                            ),
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
                if (controller.canStartWithSystem) ...[
                  SizedBox(height: tokens.sectionGap),
                  Card(
                    child: Obx(
                      () => SwitchListTile(
                        contentPadding: EdgeInsetsDirectional.symmetric(
                          horizontal: tokens.cardPadding,
                          vertical: tokens.spacingXs,
                        ),
                        title: Text(StringManager.settingsStartWithSystem.tr),
                        subtitle: Text(
                          StringManager.settingsStartWithSystemNote.tr,
                          style: muted,
                        ),
                        value: controller.startsWithSystem.value,
                        onChanged: controller.setStartWithSystem,
                      ),
                    ),
                  ),
                ],
                if (controller.startupManagedByWindows) ...[
                  SizedBox(height: tokens.sectionGap),
                  Card(
                    child: ListTile(
                      contentPadding: EdgeInsetsDirectional.symmetric(
                        horizontal: tokens.cardPadding,
                        vertical: tokens.spacingXs,
                      ),
                      title: Text(StringManager.settingsStartWithSystem.tr),
                      subtitle: Text(
                        StringManager.settingsStartupInWindows.tr,
                        style: muted,
                      ),
                      trailing: OutlinedButton(
                        onPressed: controller.openWindowsStartupSettings,
                        child: Text(StringManager.settingsStartupOpen.tr),
                      ),
                    ),
                  ),
                ],
                SizedBox(height: tokens.sectionGap),
                _AboutCard(controller: controller),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

/// Legal pages and what the app is. No company name: only the app name, version and contact.
class _AboutCard extends StatelessWidget {
  const _AboutCard({required this.controller});

  final SettingsController controller;

  @override
  Widget build(BuildContext context) {
    final tokens = context.tokens;
    final theme = Theme.of(context);
    final padding = EdgeInsetsDirectional.symmetric(
      horizontal: tokens.cardPadding,
    );
    return Card(
      child: Padding(
        padding: EdgeInsetsDirectional.symmetric(vertical: tokens.spacingXs),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Padding(
              padding: EdgeInsetsDirectional.fromSTEB(
                tokens.cardPadding,
                tokens.contentGap,
                tokens.cardPadding,
                tokens.spacingXs,
              ),
              child: Text(
                StringManager.settingsAbout.tr,
                style: theme.textTheme.labelLarge,
              ),
            ),
            for (final document in LegalDocument.values)
              ListTile(
                contentPadding: padding,
                leading: Icon(
                  document == LegalDocument.privacy
                      ? Icons.privacy_tip_outlined
                      : Icons.gavel_outlined,
                ),
                title: Text(LegalPage.titleKey(document).tr),
                trailing: const Icon(Icons.chevron_right_rounded),
                onTap: () => controller.openLegal(document),
              ),
            const Divider(),
            ListTile(
              contentPadding: padding,
              leading: const Icon(Icons.info_outline_rounded),
              title: const Text(AppInfo.name),
              subtitle: SelectableText(
                [
                  StringManager.aboutVersion.trParams({
                    'version': Formatters.digits(AppInfo.version),
                  }),
                  StringManager.aboutContact.trParams({
                    // An address reads left to right in both languages.
                    'email': '\u2066${AppInfo.contactEmail}\u2069',
                  }),
                ].join('\n'),
              ),
            ),
          ],
        ),
      ),
    );
  }
}
