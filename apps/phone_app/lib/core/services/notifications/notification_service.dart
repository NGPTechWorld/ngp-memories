import 'dart:async';
import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:flutter_local_notifications/flutter_local_notifications.dart';
import 'package:flutter_timezone/flutter_timezone.dart';
import 'package:timezone/data/latest.dart' as tzdata;
import 'package:timezone/timezone.dart' as tz;

/// Local notifications: the Android foreground-service notification while a run is active (our
/// `RunService`, which handles the Android 15+ dataSync timeout), and the iOS weekly reminder for the scheduled backup. Every call is best effort and never throws:
/// a notification that cannot be shown must not stop a backup.
class NotificationService {
  NotificationService([FlutterLocalNotificationsPlugin? plugin])
    : _plugin = plugin ?? FlutterLocalNotificationsPlugin();

  static const int runNotificationId = 7001;
  static const int reminderId = 7002;

  /// The two-week "no backup" reminder (one-off, rescheduled after every completed backup).
  static const int inactivityReminderId = 7003;

  /// Progress of a background (WorkManager) run, posted from the background isolate.
  static const int backgroundProgressId = 7004;

  /// «اكتمل…» / «توقّف…» after a run.
  static const int runResultId = 7005;
  static const String progressChannelId = 'ngp_memories_progress';
  static const String resultChannelId = 'ngp_memories_results';

  /// The «إيقاف» action on progress notifications. It opens the app, which asks to confirm.
  static const String stopActionId = 'stop';
  static const String channelId = 'ngp_memories_runs';

  /// Reminders are not run progress: their own channel, at the default importance.
  static const String reminderChannelId = 'ngp_memories_reminders';
  static const String _icon = 'ic_notification';

  final FlutterLocalNotificationsPlugin _plugin;
  bool _ready = false;

  Future<void> init({bool background = false}) async {
    if (_ready) return;
    try {
      tzdata.initializeTimeZones();
      try {
        final zone = await FlutterTimezone.getLocalTimezone();
        tz.setLocalLocation(tz.getLocation(zone.identifier));
      } on Object catch (error) {
        // Unknown zone id: tz.local stays UTC and the reminder may be off by the UTC offset.
        debugPrint('NotificationService: local time zone unknown: $error');
      }
      await _plugin.initialize(
        onDidReceiveNotificationResponse: background ? null : _onResponse,
        settings: const InitializationSettings(
          android: AndroidInitializationSettings(_icon),
          iOS: DarwinInitializationSettings(
            // Asked from the settings screen, never in the background isolate.
            requestAlertPermission: false,
            requestBadgePermission: false,
            requestSoundPermission: false,
          ),
        ),
      );
      _ready = true;
      if (!background) _listenToRunChannel();
    } on Object catch (error) {
      debugPrint('NotificationService: init failed: $error');
    }
  }

  void _onResponse(NotificationResponse response) {
    if (response.actionId == stopActionId) _stopRequests.add(null);
  }

  final StreamController<void> _stopRequests = StreamController.broadcast();

  /// «إيقاف» was tapped on a progress notification while the app was alive (in-app run or
  /// background run). The app then asks to confirm.
  Stream<void> get stopRequests => _stopRequests.stream;

  bool _launchStopTaken = false;

  /// True once when the app was opened by a «إيقاف» action (cold start).
  Future<bool> takeLaunchStopRequest() async {
    try {
      final details = await _plugin.getNotificationAppLaunchDetails();
      if ((details?.didNotificationLaunchApp ?? false) &&
          details?.notificationResponse?.actionId == stopActionId &&
          !_launchStopTaken) {
        _launchStopTaken = true;
        return true;
      }
      if (Platform.isAndroid) {
        return await _runChannel.invokeMethod<bool>('takeStopRequest') ?? false;
      }
    } on Object catch (error) {
      debugPrint('NotificationService: launch details failed: $error');
    }
    return false;
  }

  /// Notifications are allowed (Android 13+ asks; a refusal means every post is skipped).
  Future<bool> _allowed() async {
    if (!Platform.isAndroid) return true;
    try {
      return await _plugin
              .resolvePlatformSpecificImplementation<
                AndroidFlutterLocalNotificationsPlugin
              >()
              ?.areNotificationsEnabled() ??
          false;
    } on Object {
      return false;
    }
  }

  /// Android 13+ and iOS ask the user; older Android grants it at install.
  Future<bool> requestPermission() async {
    try {
      if (Platform.isAndroid) {
        return await _plugin
                .resolvePlatformSpecificImplementation<
                  AndroidFlutterLocalNotificationsPlugin
                >()
                ?.requestNotificationsPermission() ??
            false;
      }
      return await _plugin
              .resolvePlatformSpecificImplementation<
                IOSFlutterLocalNotificationsPlugin
              >()
              ?.requestPermissions(alert: true, sound: true) ??
          false;
    } on Object catch (error) {
      debugPrint('NotificationService: permission request failed: $error');
      return false;
    }
  }

  static const MethodChannel _runChannel = MethodChannel(
    'com.ngptechworld.memories/run_service',
  );

  final StreamController<void> _runTimeouts = StreamController.broadcast();
  bool _listening = false;

  /// Fires when Android ends the run's dataSync foreground service because its time budget ran
  /// out (Android 15+ `Service.onTimeout`). The service is already stopped; the run must stop.
  Stream<void> get runTimeouts {
    _listenToRunChannel();
    return _runTimeouts.stream;
  }

  void _listenToRunChannel() {
    if (_listening || !Platform.isAndroid) return;
    _listening = true;
    _runChannel.setMethodCallHandler((call) async {
      switch (call.method) {
        case 'onTimeout':
          _runTimeouts.add(null);
        case 'stopRequested':
          _stopRequests.add(null);
      }
    });
  }

  /// Starts (or updates) the foreground service that keeps an in-app run alive on Android.
  /// False when Android refused it (e.g. `ForegroundServiceStartNotAllowedException`): the run
  /// then goes on as a normal in-app run.
  ///
  /// [stopLabel] names the notification's «إيقاف» action (it opens the app to confirm).
  /// [stoppedTitle] / [stoppedBody] are posted by the service if the app is swiped away mid-run.
  Future<bool> showRunNotification({
    required String channelName,
    required String title,
    required String body,
    String? stopLabel,
    String? stoppedTitle,
    String? stoppedBody,
  }) async {
    if (!Platform.isAndroid) return false;
    try {
      return await _runChannel.invokeMethod<bool>('start', {
            'channelName': channelName,
            'title': title,
            'body': body,
            'stopLabel': stopLabel,
            'stoppedTitle': stoppedTitle,
            'stoppedBody': stoppedBody,
          }) ??
          false;
    } on Object catch (error) {
      debugPrint('NotificationService: foreground service failed: $error');
      return false;
    }
  }

  /// Progress on the in-app run's foreground notification, with a progress bar. [stoppedBody]
  /// is what the service posts if the app is swiped away now («تم حفظ X من Y…»).
  Future<void> updateRunNotification({
    required String body,
    required int done,
    required int total,
    required String stoppedBody,
  }) async {
    if (!Platform.isAndroid) return;
    try {
      await _runChannel.invokeMethod<bool>('update', {
        'body': body,
        'done': done,
        'total': total,
        'stoppedBody': stoppedBody,
      });
    } on Object catch (error) {
      debugPrint('NotificationService: progress update failed: $error');
    }
  }

  /// An ongoing progress notification for a background run, with «إيقاف».
  Future<void> showBackgroundProgress({
    required String channelName,
    required String title,
    required String body,
    required int done,
    required int total,
    required String stopLabel,
  }) async {
    if (!_ready || !await _allowed()) return;
    try {
      await _plugin.show(
        id: backgroundProgressId,
        title: title,
        body: body,
        notificationDetails: NotificationDetails(
          android: AndroidNotificationDetails(
            progressChannelId,
            channelName,
            icon: _icon,
            importance: Importance.low,
            priority: Priority.low,
            ongoing: true,
            onlyAlertOnce: true,
            showProgress: true,
            maxProgress: total,
            progress: done,
            actions: [
              AndroidNotificationAction(
                stopActionId,
                stopLabel,
                showsUserInterface: true,
                cancelNotification: false,
              ),
            ],
          ),
        ),
      );
    } on Object catch (error) {
      debugPrint('NotificationService: background progress failed: $error');
    }
  }

  Future<void> cancelBackgroundProgress() async {
    if (!_ready) return;
    try {
      await _plugin.cancel(id: backgroundProgressId);
    } on Object catch (error) {
      debugPrint('NotificationService: cancel failed: $error');
    }
  }

  /// «اكتمل النسخ…» / «توقّف النسخ…». Tapping it opens the app.
  Future<void> showRunResult({
    required String channelName,
    required String title,
    required String body,
  }) async {
    if (!_ready || !await _allowed()) return;
    try {
      await _plugin.show(
        id: runResultId,
        title: title,
        body: body,
        notificationDetails: NotificationDetails(
          android: AndroidNotificationDetails(
            resultChannelId,
            channelName,
            icon: _icon,
            styleInformation: BigTextStyleInformation(body),
          ),
          iOS: const DarwinNotificationDetails(),
        ),
      );
    } on Object catch (error) {
      debugPrint('NotificationService: result failed: $error');
    }
  }

  Future<void> hideRunNotification() async {
    if (!Platform.isAndroid) return;
    try {
      await _runChannel.invokeMethod<bool>('stop');
    } on Object catch (error) {
      debugPrint('NotificationService: stop foreground failed: $error');
    }
  }

  /// A weekly reminder at [firstSlot] (local), repeating on the same weekday and wall-clock time
  /// in the device's time zone (`flutter_timezone` → `tz.local`), also across DST changes.
  Future<void> scheduleWeeklyReminder({
    required DateTime firstSlot,
    required String channelName,
    required String title,
    required String body,
  }) async {
    if (!_ready) return;
    try {
      await _plugin.zonedSchedule(
        id: reminderId,
        scheduledDate: tz.TZDateTime(
          tz.local,
          firstSlot.year,
          firstSlot.month,
          firstSlot.day,
          firstSlot.hour,
          firstSlot.minute,
        ),
        notificationDetails: NotificationDetails(
          android: AndroidNotificationDetails(
            channelId,
            channelName,
            icon: _icon,
          ),
          iOS: const DarwinNotificationDetails(),
        ),
        androidScheduleMode: AndroidScheduleMode.inexactAllowWhileIdle,
        title: title,
        body: body,
        matchDateTimeComponents: DateTimeComponents.dayOfWeekAndTime,
      );
    } on Object catch (error) {
      debugPrint('NotificationService: reminder failed: $error');
    }
  }

  /// One notification at [at] (local); tapping it opens the app. Replaces the previous one.
  Future<void> scheduleInactivityReminder({
    required DateTime at,
    required String channelName,
    required String title,
    required String body,
  }) async {
    if (!_ready) return;
    try {
      await _plugin.zonedSchedule(
        id: inactivityReminderId,
        scheduledDate: tz.TZDateTime.from(at, tz.local),
        notificationDetails: NotificationDetails(
          android: AndroidNotificationDetails(
            reminderChannelId,
            channelName,
            icon: _icon,
          ),
          iOS: const DarwinNotificationDetails(),
        ),
        androidScheduleMode: AndroidScheduleMode.inexactAllowWhileIdle,
        title: title,
        body: body,
      );
    } on Object catch (error) {
      debugPrint('NotificationService: inactivity reminder failed: $error');
    }
  }

  Future<void> cancelInactivityReminder() async {
    if (!_ready) return;
    try {
      await _plugin.cancel(id: inactivityReminderId);
    } on Object catch (error) {
      debugPrint('NotificationService: cancel failed: $error');
    }
  }

  Future<void> cancelReminder() async {
    if (!_ready) return;
    try {
      await _plugin.cancel(id: reminderId);
    } on Object catch (error) {
      debugPrint('NotificationService: cancel failed: $error');
    }
  }
}
