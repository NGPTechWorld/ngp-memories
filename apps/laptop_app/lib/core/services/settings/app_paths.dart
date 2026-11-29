import 'dart:io';

import 'package:path/path.dart' as p;
import 'package:path_provider/path_provider.dart';

/// Where the app keeps its own files, and the defaults offered on first run.
class AppPaths {
  const AppPaths({required this.configDir, required this.homeDir});

  /// App support folder: `%APPDATA%\NGP Memories\NGP Memories` on Windows (from the runner's
  /// CompanyName / ProductName), inside the sandbox container on macOS.
  final Directory configDir;

  /// The user's home folder; null when the OS did not say.
  final String? homeDir;

  static Future<AppPaths> resolve() async => AppPaths(
    configDir: await getApplicationSupportDirectory(),
    homeDir:
        Platform.environment['USERPROFILE'] ?? Platform.environment['HOME'],
  );

  /// `~/Pictures/NGP Memories` (spec §4).
  String get defaultLibraryPath =>
      p.join(homeDir ?? configDir.path, 'Pictures', 'NGP Memories');

  /// The computer name, without the `.local` suffix macOS adds.
  static String defaultLaptopName() {
    final name = Platform.localHostname.trim();
    final withoutLocal = name.toLowerCase().endsWith('.local')
        ? name.substring(0, name.length - '.local'.length)
        : name;
    return withoutLocal.isEmpty ? 'NGP Memories' : withoutLocal;
  }
}
