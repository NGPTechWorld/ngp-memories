import 'dart:io';

import 'package:flutter/material.dart';
import 'package:window_manager/window_manager.dart';

import 'package:laptop_app/core/app/app.dart';
import 'package:laptop_app/core/config/app_binding.dart';
import 'package:laptop_app/core/services/desktop/instance_lock.dart';
import 'package:laptop_app/core/services/desktop/startup_service.dart';
import 'package:laptop_app/core/services/settings/app_paths.dart';
import 'package:laptop_app/core/services/settings/settings_store.dart';
import 'package:laptop_app/core/translations/app_translation.dart';
import 'package:laptop_app/data/entity/laptop_settings.dart';

Future<void> main(List<String> args) async {
  WidgetsFlutterBinding.ensureInitialized();
  await windowManager.ensureInitialized();
  final paths = await AppPaths.resolve();
  final translations = await AppTranslations.load();
  final saved = await _savedSettings(paths);
  // Started by Windows at sign-in: stay in the tray, unless first-run setup is still to do.
  final startHidden =
      args.contains(StartupService.autostartArgument) && saved != null;

  await windowManager.waitUntilReadyToShow(
    const WindowOptions(
      size: Size(1200, 820),
      minimumSize: Size(720, 560),
      center: true,
      title: 'NGP Memories',
    ),
    () async {
      if (startHidden) return;
      await windowManager.show();
      await windowManager.focus();
    },
  );

  final lock = await InstanceLock.acquire(paths.configDir);
  if (lock == null) {
    // A second copy started at sign-in has nothing to say: the first one is already running.
    if (startHidden) exit(0);
    runApp(AlreadyRunningApp(translations: translations));
    return;
  }

  AppBinding(
    paths: paths,
    lock: lock,
    initialLanguage: _languageOf(saved),
  ).dependencies();
  await AppBinding.init(translations);
  runApp(MyApp(translations: translations));
}

/// The saved settings map, or null on first run or when it cannot be read.
Future<Map<String, Object?>?> _savedSettings(AppPaths paths) async {
  try {
    return await SettingsStore(paths.configDir).read();
  } on Object {
    return null;
  }
}

/// The saved language so the first frame is already in it; Arabic otherwise.
String _languageOf(Map<String, Object?>? saved) {
  final code = saved?['language_code'];
  return code is String ? code : LaptopSettings.defaultLanguageCode;
}
