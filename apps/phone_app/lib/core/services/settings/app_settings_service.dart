import 'package:get/get.dart';

import '/core/services/cache/cache_keys.dart';
import '/core/services/cache/cache_service.dart';
import '/core/services/settings/album_filter.dart';

enum BackupMode {
  manual,
  automatic,
  scheduled;

  static BackupMode fromName(Object? name) => BackupMode.values.firstWhere(
    (mode) => mode.name == name,
    orElse: () => BackupMode.manual,
  );
}

/// When the scheduled backup runs: a weekday ([DateTime.monday]…[DateTime.sunday]) and a local
/// time of day in minutes.
class BackupSchedule {
  const BackupSchedule({
    required this.mode,
    this.weekday = defaultWeekday,
    this.minuteOfDay = defaultMinuteOfDay,
  });

  /// Thursday 21:00, the brand's "نسخة الخميس".
  static const int defaultWeekday = DateTime.thursday;
  static const int defaultMinuteOfDay = 21 * 60;

  final BackupMode mode;
  final int weekday;
  final int minuteOfDay;
}

/// User preferences: language, backup mode, schedule and album choice. Kept in `GetStorage` via [CacheService].
class AppSettingsService extends GetxService {
  AppSettingsService(this._cache);

  final CacheService _cache;

  final RxString languageCode = 'ar'.obs;
  final Rx<BackupMode> mode = BackupMode.manual.obs;
  final RxInt weekday = BackupSchedule.defaultWeekday.obs;
  final RxInt minuteOfDay = BackupSchedule.defaultMinuteOfDay.obs;
  final Rx<AlbumFilter> albumFilter = AlbumFilter.all.obs;

  /// A notification after two weeks without a completed backup. On by default.
  final RxBool inactivityReminder = true.obs;

  /// Called once after the cache is ready.
  void load() {
    final lang = _cache.getData(key: kLanguageCode);
    languageCode.value = lang == 'en' ? 'en' : 'ar';
    mode.value = BackupMode.fromName(_cache.getData(key: kBackupMode));
    final day = _cache.getData(key: kScheduleWeekday);
    if (day is int && day >= DateTime.monday && day <= DateTime.sunday) {
      weekday.value = day;
    }
    final minute = _cache.getData(key: kScheduleMinuteOfDay);
    if (minute is int && minute >= 0 && minute < 24 * 60) {
      minuteOfDay.value = minute;
    }
    final albums = _cache.getData(key: kAlbumFilterAlbums);
    albumFilter.value = AlbumFilter(
      mode: AlbumFilterMode.fromName(_cache.getData(key: kAlbumFilterMode)),
      albums: albums is List ? {...albums.whereType<String>()} : const {},
    );
    inactivityReminder.value =
        _cache.getData(key: kInactivityReminder) as bool? ?? true;
  }

  Future<void> setInactivityReminder(bool value) async {
    inactivityReminder.value = value;
    await _cache.saveData(key: kInactivityReminder, value: value);
  }

  BackupSchedule get schedule => BackupSchedule(
    mode: mode.value,
    weekday: weekday.value,
    minuteOfDay: minuteOfDay.value,
  );

  Future<void> setLanguage(String code) async {
    languageCode.value = code;
    await _cache.saveData(key: kLanguageCode, value: code);
  }

  Future<void> setSchedule(BackupSchedule schedule) async {
    mode.value = schedule.mode;
    weekday.value = schedule.weekday;
    minuteOfDay.value = schedule.minuteOfDay;
    await _cache.saveData(key: kBackupMode, value: schedule.mode.name);
    await _cache.saveData(key: kScheduleWeekday, value: schedule.weekday);
    await _cache.saveData(
      key: kScheduleMinuteOfDay,
      value: schedule.minuteOfDay,
    );
  }

  Future<void> setAlbumFilter(AlbumFilter filter) async {
    albumFilter.value = filter;
    await _cache.saveData(key: kAlbumFilterMode, value: filter.mode.name);
    await _cache.saveData(
      key: kAlbumFilterAlbums,
      value: filter.albums.toList()..sort(),
    );
  }
}
