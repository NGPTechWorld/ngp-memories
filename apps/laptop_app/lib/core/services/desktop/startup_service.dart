import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:get/get.dart';
import 'package:url_launcher/url_launcher.dart';

/// Where the "start with the system" command is kept. `WindowsStartupRegistry` in the app, a
/// fake in tests.
abstract class StartupRegistry {
  /// The saved command line, or null when there is none.
  Future<String?> read();

  Future<void> write(String command);

  Future<void> delete();
}

/// The current user's `Run` key: no admin rights needed, and Windows lists it under
/// Task Manager → Startup apps, where the user can also turn it off.
class WindowsStartupRegistry implements StartupRegistry {
  static const _key = r'HKCU\Software\Microsoft\Windows\CurrentVersion\Run';
  static const _valueName = 'NGP Memories';

  @override
  Future<String?> read() async {
    final result = await Process.run('reg', ['query', _key, '/v', _valueName]);
    if (result.exitCode != 0) return null;
    final match = RegExp(
      r'REG_SZ\s+(.+)$',
      multiLine: true,
    ).firstMatch('${result.stdout}');
    return match?.group(1)?.trim();
  }

  @override
  Future<void> write(String command) => _run([
    'add',
    _key,
    '/v',
    _valueName,
    '/t',
    'REG_SZ',
    '/d',
    command,
    '/f',
  ]);

  @override
  Future<void> delete() => _run(['delete', _key, '/v', _valueName, '/f']);

  static Future<void> _run(List<String> arguments) async {
    final result = await Process.run('reg', arguments);
    if (result.exitCode != 0) {
      throw ProcessException('reg', arguments, '${result.stderr}');
    }
  }
}

/// Starts the app hidden in the tray when the user signs in, so phones can back up at any time
/// without anyone opening it. On by default: turned on once, on the first launch; after that
/// the user's choice stays.
class StartupService extends GetxService {
  StartupService({
    required this._registry,
    required this._marker,
    required this._executable,
    bool? isSupported,
    bool? isPackaged,
    Future<bool> Function(Uri uri)? openUri,
  }) : _openUri = openUri ?? launchUrl,
       isPackaged = isPackaged ?? _runsFromPackage(),
       isSupported =
           (isSupported ?? Platform.isWindows) &&
           !(isPackaged ?? _runsFromPackage());

  /// A Microsoft Store (MSIX) install runs from `C:\Program Files\WindowsApps`.
  static bool _runsFromPackage() =>
      Platform.isWindows &&
      Platform.resolvedExecutable.toLowerCase().contains(r'\windowsapps');

  /// Windows' own page where the user turns startup apps on and off.
  static final Uri windowsStartupSettings = Uri.parse(
    'ms-settings:startupapps',
  );

  /// Passed by the startup command: the window stays hidden in the tray.
  static const String autostartArgument = '--autostart';

  final StartupRegistry _registry;
  final Future<bool> Function(Uri uri) _openUri;

  /// Exists once the default was applied, so turning it off is never undone by a later launch.
  final File _marker;
  final String _executable;

  /// The registry switch is used (a zip install on Windows).
  final bool isSupported;

  /// Installed from the Microsoft Store: the package's startup task starts the app, and the user
  /// turns it on or off in Windows settings, not here (a packaged app cannot write the `Run` key).
  final bool isPackaged;

  final RxBool enabled = false.obs;

  String get command => '"$_executable" $autostartArgument';

  Future<void> init() async {
    if (!isSupported) return;
    try {
      if (!await _marker.exists()) {
        await _registry.write(command);
        await _marker.create(recursive: true);
        enabled.value = true;
        return;
      }
      final saved = await _registry.read();
      // The folder was moved or a new version unzipped elsewhere: follow the running copy.
      if (saved != null && saved != command) await _registry.write(command);
      enabled.value = saved != null;
    } on Object catch (error) {
      debugPrint('StartupService: $error');
    }
  }

  /// Store installs: Windows Settings > Apps > Startup. False when Windows did not open it.
  Future<bool> openWindowsStartupSettings() async {
    try {
      return await _openUri(windowsStartupSettings);
    } on Object catch (error) {
      debugPrint('StartupService: $error');
      return false;
    }
  }

  /// False when the system refused the change; [enabled] then keeps the real state.
  Future<bool> setEnabled(bool value) async {
    if (!isSupported) return false;
    try {
      if (value) {
        await _registry.write(command);
      } else {
        await _registry.delete();
      }
      await _marker.create(recursive: true);
      enabled.value = value;
      return true;
    } on Object catch (error) {
      debugPrint('StartupService: $error');
      enabled.value = await _registry.read().then(
        (saved) => saved != null,
        onError: (_) => enabled.value,
      );
      return false;
    }
  }
}
