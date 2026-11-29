import 'package:get/get.dart';

import '/core/services/cache/cache_keys.dart';
import '/core/services/cache/cache_service.dart';
import '/core/services/notifications/notification_service.dart';
import '/core/services/settings/app_settings_service.dart';
import '/core/utils/string_manager.dart';
import '/data/repos/status_repository.dart';

/// The «صرلك أسبوعين بلا نسخ» notification: one, 14 days after the last completed backup (or
/// the first launch), moved forward after every completed backup.
abstract class ReminderRepository {
  /// Schedules the reminder from the saved status, or cancels it when switched off. Called at
  /// app start, after every completed backup (UI and background) and when the switch changes.
  /// Never throws.
  Future<void> refresh();
}

class ImpReminderRepository implements ReminderRepository {
  ImpReminderRepository({
    required this._notifications,
    required this._settings,
    required this._status,
    required this._cache,
    DateTime Function()? clock,
  }) : _clock = clock ?? DateTime.now;

  final NotificationService _notifications;
  final AppSettingsService _settings;
  final StatusRepository _status;
  final CacheService _cache;
  final DateTime Function() _clock;

  static const Duration remindAfter = Duration(days: 14);

  /// Local hour the reminder shows at: an evening, when people are home on their Wi-Fi.
  static const int reminderHour = 19;

  /// [remindAfter] after the last completed backup (or the first launch), at [reminderHour] that
  /// day. When that is already past: the next [reminderHour] from [now], never right away.
  static DateTime dueAt({
    DateTime? lastSuccessAt,
    required DateTime firstLaunchAt,
    required DateTime now,
  }) {
    final from = (lastSuccessAt ?? firstLaunchAt).toLocal().add(remindAfter);
    final due = DateTime(from.year, from.month, from.day, reminderHour);
    if (due.isAfter(now)) return due;
    final today = DateTime(now.year, now.month, now.day, reminderHour);
    return today.isAfter(now) ? today : today.add(const Duration(days: 1));
  }

  @override
  Future<void> refresh() async {
    if (!_settings.inactivityReminder.value) {
      await _notifications.cancelInactivityReminder();
      return;
    }
    final status = (await _status.read()).data;
    await _notifications.scheduleInactivityReminder(
      at: dueAt(
        lastSuccessAt: status?.lastSuccessAt,
        firstLaunchAt: await _firstLaunchAt(),
        now: _clock(),
      ),
      channelName: StringManager.reminderChannel.tr,
      title: StringManager.inactivityReminderTitle.tr,
      body: StringManager.inactivityReminderBody.tr,
    );
  }

  Future<DateTime> _firstLaunchAt() async {
    final saved = DateTime.tryParse('${_cache.getData(key: kFirstLaunchAt)}');
    if (saved != null) return saved;
    final now = _clock();
    await _cache.saveData(
      key: kFirstLaunchAt,
      value: now.toUtc().toIso8601String(),
    );
    return now;
  }
}
