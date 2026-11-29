import 'dart:io';

import 'package:flutter/material.dart';
import 'package:get/get.dart';

import '/core/routes/app_routes.dart';
import '/core/services/background/background_texts.dart';
import '/core/services/notifications/notification_service.dart';
import '/core/services/settings/app_settings_service.dart';
import '/core/utils/helper/album_summary.dart';
import '/core/utils/helper/date_helper.dart';
import '/core/utils/helper/format_helper.dart';
import '/core/utils/string_manager.dart';
import '/data/repos/app_info_repository.dart';
import '/data/repos/pairing_repository.dart';
import '/data/repos/reminder_repository.dart';
import '/features/widgets/permission_guide_sheet.dart';

class SettingsController extends GetxController {
  SettingsController({bool? isIOS}) : isIOS = isIOS ?? Platform.isIOS;

  final AppSettingsService _settings = Get.find<AppSettingsService>();
  final PairingRepository _pairing = Get.find<PairingRepository>();
  final NotificationService _notifications = Get.find<NotificationService>();
  final AppInfoRepository _appInfo = Get.find<AppInfoRepository>();
  final ReminderRepository _reminder = Get.find<ReminderRepository>();

  RxBool get inactivityReminder => _settings.inactivityReminder;

  /// «ذكّرني إذا مرّ أسبوعين بلا نسخ». Turning it on asks for notifications (Android 13+).
  Future<void> setInactivityReminder(bool value) async {
    if (value) await _notifications.requestPermission();
    await _settings.setInactivityReminder(value);
    await _reminder.refresh();
  }

  /// "Version 1.0.0"; empty until read.
  final RxString versionLabel = ''.obs;

  final bool isIOS;

  Rx<BackupMode> get mode => _settings.mode;
  RxInt get weekday => _settings.weekday;
  RxInt get minuteOfDay => _settings.minuteOfDay;
  RxString get languageCode => _settings.languageCode;

  /// «كل الصور» / «بس ٣ ألبوم» / «كل شي إلا ٢ ألبوم».
  String get albumsSummary =>
      albumFilterSummary(_settings.albumFilter.value, languageCode.value);

  void openAlbums() => Get.toNamed(AppRoutes.albumsRoute);

  Future<void> openPermissionGuide() =>
      showPermissionGuide(languageCode: languageCode.value);

  String get laptopName => _pairing.current?.laptopName ?? '';

  @override
  void onInit() {
    super.onInit();
    loadVersion();
  }

  Future<void> loadVersion() async {
    final result = await _appInfo.version();
    if (!result.success) return;
    versionLabel.value = StringManager.aboutVersion.trParams({
      'version': localizeDigits(result.data!, languageCode.value),
    });
  }

  /// The About row names the app only (no company name in the UI).
  String get aboutTitle => StringManager.appName.tr;

  String get contactEmail => StringManager.aboutEmail.tr;

  void openLegal(LegalDocument document) =>
      Get.toNamed(AppRoutes.legalRoute, arguments: document);

  String weekdayLabel(int day) => weekdayName(day, languageCode.value);

  String get timeLabel =>
      formatMinuteOfDay(minuteOfDay.value, languageCode.value);

  TimeOfDay get time =>
      TimeOfDay(hour: minuteOfDay.value ~/ 60, minute: minuteOfDay.value % 60);

  Future<void> setMode(BackupMode value) async {
    if (value != BackupMode.manual) {
      // Background runs show a notification on Android; iOS reminders need it too.
      await _notifications.requestPermission();
    }
    await _save(mode: value);
  }

  Future<void> setWeekday(int value) => _save(weekday: value);

  Future<void> setTime(TimeOfDay value) =>
      _save(minuteOfDay: value.hour * 60 + value.minute);

  Future<void> setLanguage(String code) async {
    if (code == languageCode.value) return;
    await _settings.setLanguage(code);
    await Get.updateLocale(Locale(code));
    // Notification texts are stored with the schedule: rewrite them in the new language.
    await applySavedSchedule();
  }

  /// Stops background runs and forgets the laptop; its copies stay on the laptop.
  Future<void> unpair() async {
    await _settings.setSchedule(const BackupSchedule(mode: BackupMode.manual));
    await applySavedSchedule();
    await _pairing.unpair();
    Get.offAllNamed(AppRoutes.onboardingRoute);
  }

  Future<void> _save({BackupMode? mode, int? weekday, int? minuteOfDay}) async {
    final current = _settings.schedule;
    await _settings.setSchedule(
      BackupSchedule(
        mode: mode ?? current.mode,
        weekday: weekday ?? current.weekday,
        minuteOfDay: minuteOfDay ?? current.minuteOfDay,
      ),
    );
    await applySavedSchedule();
  }
}
