import 'package:flutter/material.dart';
import 'package:get/get.dart';

import '/core/services/settings/app_settings_service.dart';
import '/core/themes/memories_tokens.dart';
import '/core/utils/string_manager.dart';
import '/data/repos/app_info_repository.dart';
import '/features/settings/settings_controller.dart';
import '/features/widgets/notice_banner.dart';
import '/features/widgets/status_chip.dart';

class SettingsPage extends GetView<SettingsController> {
  const SettingsPage({super.key});

  @override
  Widget build(BuildContext context) {
    final tokens = context.tokens;
    final text = Theme.of(context).textTheme;
    return Scaffold(
      appBar: AppBar(title: Text(StringManager.settings.tr)),
      body: SafeArea(
        child: Obx(
          () => ListView(
            padding: EdgeInsetsDirectional.all(tokens.pagePadding),
            children: [
              Text(StringManager.settingsMode.tr, style: text.titleMedium),
              SizedBox(height: tokens.iconLabelGap),
              RadioGroup<BackupMode>(
                groupValue: controller.mode.value,
                onChanged: (mode) {
                  if (mode != null) controller.setMode(mode);
                },
                child: Card(
                  child: Column(
                    children: [
                      _ModeTile(
                        mode: BackupMode.manual,
                        title: StringManager.modeManual.tr,
                        hint: StringManager.modeManualHint.tr,
                      ),
                      _ModeTile(
                        mode: BackupMode.automatic,
                        title: StringManager.modeAutomatic.tr,
                        hint: StringManager.modeAutomaticHint.tr,
                      ),
                      _ModeTile(
                        mode: BackupMode.scheduled,
                        title: StringManager.modeScheduled.tr,
                        hint: StringManager.modeScheduledHint.tr,
                      ),
                    ],
                  ),
                ),
              ),
              if (controller.mode.value == BackupMode.scheduled) ...[
                SizedBox(height: tokens.contentGap),
                Card(
                  child: Column(
                    children: [
                      ListTile(
                        title: Text(StringManager.scheduleDay.tr),
                        trailing: DropdownButton<int>(
                          key: const ValueKey('schedule-day'),
                          value: controller.weekday.value,
                          underline: const SizedBox.shrink(),
                          onChanged: (day) {
                            if (day != null) controller.setWeekday(day);
                          },
                          items: [
                            for (
                              var day = DateTime.monday;
                              day <= DateTime.sunday;
                              day++
                            )
                              DropdownMenuItem(
                                value: day,
                                child: Text(controller.weekdayLabel(day)),
                              ),
                          ],
                        ),
                      ),
                      ListTile(
                        title: Text(StringManager.scheduleTime.tr),
                        trailing: TextButton(
                          key: const ValueKey('schedule-time'),
                          onPressed: () async {
                            final picked = await showTimePicker(
                              context: context,
                              initialTime: controller.time,
                              // The app always shows the 12-hour clock.
                              builder: (context, child) => MediaQuery(
                                data: MediaQuery.of(
                                  context,
                                ).copyWith(alwaysUse24HourFormat: false),
                                child: child!,
                              ),
                            );
                            if (picked != null) controller.setTime(picked);
                          },
                          child: Text(controller.timeLabel),
                        ),
                      ),
                    ],
                  ),
                ),
                if (controller.isIOS) ...[
                  SizedBox(height: tokens.contentGap),
                  NoticeBanner(
                    text: StringManager.iosScheduleNote.tr,
                    tone: CardTone.pending,
                  ),
                ],
              ],
              SizedBox(height: tokens.contentGap),
              Card(
                child: Obx(
                  () => SwitchListTile(
                    key: const ValueKey('inactivity-reminder'),
                    secondary: const Icon(Icons.notifications_outlined),
                    title: Text(StringManager.settingsInactivityReminder.tr),
                    subtitle: Text(
                      StringManager.settingsInactivityReminderNote.tr,
                    ),
                    value: controller.inactivityReminder.value,
                    onChanged: controller.setInactivityReminder,
                  ),
                ),
              ),
              SizedBox(height: tokens.sectionGap),
              Text(StringManager.settingsAlbums.tr, style: text.titleMedium),
              SizedBox(height: tokens.iconLabelGap),
              Card(
                child: ListTile(
                  key: const ValueKey('open-albums'),
                  leading: const Icon(Icons.photo_album_outlined),
                  title: Text(controller.albumsSummary),
                  trailing: const Icon(Icons.chevron_right_rounded),
                  onTap: controller.openAlbums,
                ),
              ),
              SizedBox(height: tokens.sectionGap),
              Text(
                StringManager.settingsPhotoAccess.tr,
                style: text.titleMedium,
              ),
              SizedBox(height: tokens.iconLabelGap),
              Card(
                child: ListTile(
                  key: const ValueKey('open-permission-guide'),
                  leading: const Icon(Icons.photo_library_outlined),
                  title: Text(StringManager.settingsPhotoAccessHint.tr),
                  trailing: const Icon(Icons.chevron_right_rounded),
                  onTap: controller.openPermissionGuide,
                ),
              ),
              SizedBox(height: tokens.sectionGap),
              Text(StringManager.settingsLanguage.tr, style: text.titleMedium),
              SizedBox(height: tokens.iconLabelGap),
              SegmentedButton<String>(
                key: const ValueKey('language'),
                segments: [
                  ButtonSegment(
                    value: 'ar',
                    label: Text(StringManager.langArabic.tr),
                  ),
                  ButtonSegment(
                    value: 'en',
                    label: Text(StringManager.langEnglish.tr),
                  ),
                ],
                selected: {controller.languageCode.value},
                onSelectionChanged: (value) =>
                    controller.setLanguage(value.first),
              ),
              SizedBox(height: tokens.sectionGap),
              Text(StringManager.settingsLaptop.tr, style: text.titleMedium),
              SizedBox(height: tokens.iconLabelGap),
              Card(
                child: ListTile(
                  leading: const Icon(Icons.laptop_rounded),
                  title: Text(
                    StringManager.pairedWith.trParams({
                      'name': controller.laptopName,
                    }),
                  ),
                ),
              ),
              SizedBox(height: tokens.contentGap),
              OutlinedButton.icon(
                key: const ValueKey('unpair'),
                onPressed: () => _confirmUnpair(context),
                icon: const Icon(Icons.link_off_rounded),
                label: Text(StringManager.unpair.tr),
              ),
              SizedBox(height: tokens.sectionGap),
              Text(StringManager.settingsAbout.tr, style: text.titleMedium),
              SizedBox(height: tokens.iconLabelGap),
              Card(
                child: Column(
                  children: [
                    ListTile(
                      key: const ValueKey('open-privacy'),
                      leading: const Icon(Icons.privacy_tip_outlined),
                      title: Text(StringManager.privacyPolicy.tr),
                      onTap: () => controller.openLegal(LegalDocument.privacy),
                    ),
                    ListTile(
                      key: const ValueKey('open-terms'),
                      leading: const Icon(Icons.description_outlined),
                      title: Text(StringManager.termsOfUse.tr),
                      onTap: () => controller.openLegal(LegalDocument.terms),
                    ),
                    ListTile(
                      key: const ValueKey('about'),
                      leading: const Icon(Icons.info_outline_rounded),
                      title: Text(controller.aboutTitle),
                      subtitle: SelectableText(
                        [
                          if (controller.versionLabel.value.isNotEmpty)
                            controller.versionLabel.value,
                          '${StringManager.aboutContact.tr}: '
                              '${controller.contactEmail}',
                        ].join('\n'),
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Future<void> _confirmUnpair(BuildContext context) async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: Text(StringManager.unpair.tr),
        content: Text(StringManager.unpairConfirm.tr),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(context).pop(false),
            child: Text(StringManager.cancel.tr),
          ),
          FilledButton(
            onPressed: () => Navigator.of(context).pop(true),
            child: Text(StringManager.confirm.tr),
          ),
        ],
      ),
    );
    if (confirmed ?? false) await controller.unpair();
  }
}

class _ModeTile extends StatelessWidget {
  const _ModeTile({
    required this.mode,
    required this.title,
    required this.hint,
  });

  final BackupMode mode;
  final String title;
  final String hint;

  @override
  Widget build(BuildContext context) {
    return RadioListTile<BackupMode>(
      key: ValueKey('mode-${mode.name}'),
      value: mode,
      title: Text(title),
      subtitle: Text(hint),
    );
  }
}
