import 'package:flutter_test/flutter_test.dart';
import 'package:phone_app/core/services/cache/cache_keys.dart';
import 'package:phone_app/core/services/settings/app_settings_service.dart';
import 'package:phone_app/data/entity/backup_status_entity.dart';
import 'package:phone_app/data/repos/reminder_repository.dart';

import '../../support/fakes.dart';
import '../../support/feature_fakes.dart';

void main() {
  group('when the two-week reminder is due', () {
    final now = DateTime(2026, 11, 29, 15);

    test('14 days after the last completed backup, in the evening', () {
      expect(
        ImpReminderRepository.dueAt(
          lastSuccessAt: DateTime(2026, 11, 20, 9),
          firstLaunchAt: DateTime(2026, 11, 1),
          now: now,
        ),
        DateTime(2026, 12, 4, 19),
      );
    });

    test('never backed up: 14 days from the first launch', () {
      expect(
        ImpReminderRepository.dueAt(
          firstLaunchAt: DateTime(2026, 11, 28, 22),
          now: now,
        ),
        DateTime(2026, 12, 12, 19),
      );
    });

    test('already overdue: the next evening, never right away', () {
      expect(
        ImpReminderRepository.dueAt(
          lastSuccessAt: DateTime(2026, 10, 1),
          firstLaunchAt: DateTime(2026, 9, 1),
          now: now,
        ),
        DateTime(2026, 11, 29, 19),
      );
      expect(
        ImpReminderRepository.dueAt(
          lastSuccessAt: DateTime(2026, 10, 1),
          firstLaunchAt: DateTime(2026, 9, 1),
          now: DateTime(2026, 11, 29, 20),
        ),
        DateTime(2026, 11, 30, 19),
      );
    });
  });

  group('refresh', () {
    late MemoryCacheService cache;
    late AppSettingsService settings;
    late FakeNotificationService notifications;
    late FakeStatusRepository status;
    final now = DateTime(2026, 11, 29, 15);

    ImpReminderRepository create() => ImpReminderRepository(
      notifications: notifications,
      settings: settings,
      status: status,
      cache: cache,
      clock: () => now,
    );

    setUp(() async {
      cache = MemoryCacheService();
      settings = AppSettingsService(cache)..load();
      notifications = FakeNotificationService();
      status = FakeStatusRepository();
    });

    test('schedules from the last completed backup', () async {
      status.status = BackupStatusEntity(
        lastSuccessAt: DateTime(2026, 11, 28, 10).toUtc(),
      );
      await create().refresh();
      expect(notifications.inactivityAt, DateTime(2026, 12, 12, 19));
    });

    test('a new completed backup moves it', () async {
      final reminder = create();
      status.status = BackupStatusEntity(
        lastSuccessAt: DateTime(2026, 11, 20, 10).toUtc(),
      );
      await reminder.refresh();
      expect(notifications.inactivityAt, DateTime(2026, 12, 4, 19));
      status.status = BackupStatusEntity(
        lastSuccessAt: DateTime(2026, 11, 29, 14).toUtc(),
      );
      await reminder.refresh();
      expect(notifications.inactivityAt, DateTime(2026, 12, 13, 19));
    });

    test('remembers the first launch', () async {
      await create().refresh();
      expect(cache.getData(key: kFirstLaunchAt), isNotNull);
      expect(notifications.inactivityAt, DateTime(2026, 12, 13, 19));
    });

    test('switched off: cancelled, nothing scheduled', () async {
      await settings.setInactivityReminder(false);
      await create().refresh();
      expect(notifications.inactivityCancels, 1);
      expect(notifications.inactivityAt, isNull);
    });
  });
}
