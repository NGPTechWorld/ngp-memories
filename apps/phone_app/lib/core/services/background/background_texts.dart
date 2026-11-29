import 'package:get/get.dart';

import '/core/services/background/background_scheduler.dart';
import '/core/services/settings/app_settings_service.dart';
import '/core/utils/helper/date_helper.dart';
import '/core/utils/string_manager.dart';

/// Notification texts in the user's language for the current schedule.
BackgroundTexts backgroundTextsFor(AppSettingsService settings) {
  final day = weekdayName(settings.weekday.value, settings.languageCode.value);
  return BackgroundTexts(
    channelName: StringManager.notificationChannel.tr,
    runTitle: StringManager.runNotificationTitle.tr,
    runBody: StringManager.runNotificationBody.tr,
    reminderTitle: StringManager.reminderTitle.tr,
    reminderBody: StringManager.reminderBody.trParams({'day': day}),
  );
}

/// Makes the OS schedule match the saved settings. [atStartup] only re-syncs (see
/// [BackgroundScheduler.apply]).
Future<void> applySavedSchedule({String? currentTask, bool atStartup = false}) {
  final settings = Get.find<AppSettingsService>();
  return Get.find<BackgroundScheduler>().apply(
    settings.schedule,
    backgroundTextsFor(settings),
    currentTask: currentTask,
    atStartup: atStartup,
  );
}
