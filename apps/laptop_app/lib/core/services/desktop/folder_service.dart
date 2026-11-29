import 'dart:io';

import 'package:file_picker/file_picker.dart';
import 'package:url_launcher/url_launcher.dart';

/// Picks and opens folders through the OS.
abstract class FolderService {
  /// Null when the user cancelled.
  Future<String?> pickFolder({String? initialPath, String? title});

  /// True when the OS opened it.
  Future<bool> openFolder(String path);
}

class ImpFolderService implements FolderService {
  @override
  Future<String?> pickFolder({String? initialPath, String? title}) async {
    final start = initialPath != null && Directory(initialPath).existsSync()
        ? initialPath
        : null;
    final picked = await FilePicker.pickDirectory(
      dialogTitle: title,
      initialDirectory: start,
    );
    return picked?.toFilePath();
  }

  @override
  Future<bool> openFolder(String path) async {
    final dir = Directory(path);
    if (!await dir.exists()) await dir.create(recursive: true);
    return launchUrl(Uri.directory(path));
  }
}
