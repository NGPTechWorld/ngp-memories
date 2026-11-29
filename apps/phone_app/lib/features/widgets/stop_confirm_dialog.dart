import 'package:flutter/material.dart';
import 'package:get/get.dart';

import '/core/utils/string_manager.dart';

/// Asks before stopping a run; true when the user chose «إيقاف». Injected into controllers so
/// tests answer without a dialog.
typedef StopConfirm = Future<bool> Function({required bool restore});

Future<bool> confirmStop({required bool restore}) async {
  final stop = await Get.dialog<bool>(
    Builder(
      builder: (context) {
        final colors = Theme.of(context).colorScheme;
        return AlertDialog(
          title: Text(
            restore
                ? StringManager.confirmStopRestoreTitle.tr
                : StringManager.confirmStopBackupTitle.tr,
          ),
          content: Text(
            restore
                ? StringManager.confirmStopRestoreBody.tr
                : StringManager.confirmStopBackupBody.tr,
          ),
          actions: [
            TextButton(
              key: const ValueKey('stop-keep'),
              onPressed: () => Get.back(result: false),
              child: Text(
                restore
                    ? StringManager.keepRestore.tr
                    : StringManager.keepBackup.tr,
              ),
            ),
            FilledButton(
              key: const ValueKey('stop-confirm'),
              style: FilledButton.styleFrom(
                backgroundColor: colors.error,
                foregroundColor: colors.onError,
              ),
              onPressed: () => Get.back(result: true),
              child: Text(StringManager.confirmStop.tr),
            ),
          ],
        );
      },
    ),
  );
  return stop ?? false;
}
