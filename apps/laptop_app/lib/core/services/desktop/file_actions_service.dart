import 'dart:io';

import 'package:path/path.dart' as p;
import 'package:url_launcher/url_launcher.dart';

/// Opens library files through the OS.
abstract class FileActionsService {
  /// Opens [path] in the app the OS uses for its type. True when the OS took it.
  Future<bool> openFile(String path);

  /// Opens the file manager with [path] selected. True when it started.
  Future<bool> showInFolder(String path);
}

class ImpFileActionsService implements FileActionsService {
  @override
  Future<bool> openFile(String path) async {
    if (!await File(path).exists()) return false;
    return launchUrl(Uri.file(path));
  }

  @override
  Future<bool> showInFolder(String path) async {
    if (!await File(path).exists()) return false;
    try {
      if (Platform.isWindows) {
        // `explorer /select,<path>`; explorer's exit code is 1 even on success, so it is not read.
        await Process.start('explorer.exe', [
          '/select,',
          p.normalize(path),
        ], mode: ProcessStartMode.detached);
        return true;
      }
      if (Platform.isMacOS) {
        return (await Process.run('open', ['-R', path])).exitCode == 0;
      }
      return launchUrl(Uri.directory(p.dirname(path)));
    } on ProcessException {
      return false;
    }
  }
}
