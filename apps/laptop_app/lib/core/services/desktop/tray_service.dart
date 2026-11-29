import 'dart:async';
import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:get/get.dart';
import 'package:tray_manager/tray_manager.dart';
import 'package:window_manager/window_manager.dart';

import 'package:laptop_app/core/utils/string_manager.dart';

/// Keeps the app alive in the tray (Windows) / menu bar (macOS): closing the window hides it so
/// scheduled phone backups can still reach the server. The tray menu has Open and Quit.
class TrayService extends GetxService with TrayListener, WindowListener {
  TrayService({required this.onQuit});

  /// Stops the server before the process ends.
  final Future<void> Function() onQuit;

  static const _openKey = 'open';
  static const _quitKey = 'quit';
  bool _quitting = false;

  Future<void> init() async {
    await windowManager.setPreventClose(true);
    windowManager.addListener(this);
    trayManager.addListener(this);
    await trayManager.setIcon(
      Platform.isWindows
          ? 'assets/images/tray_icon.ico'
          : 'assets/images/tray_icon.png',
      isTemplate: false,
    );
    await refreshMenu();
  }

  /// Rebuilds the menu labels, e.g. after the language changes.
  Future<void> refreshMenu() async {
    await trayManager.setToolTip(StringManager.appTitle.tr);
    await trayManager.setContextMenu(
      Menu(
        items: [
          MenuItem(key: _openKey, label: StringManager.trayOpen.tr),
          MenuItem.separator(),
          MenuItem(key: _quitKey, label: StringManager.trayQuit.tr),
        ],
      ),
    );
  }

  Future<void> show() async {
    await windowManager.show();
    await windowManager.focus();
  }

  Future<void> quit() async {
    if (_quitting) return;
    _quitting = true;
    try {
      await onQuit();
    } finally {
      await trayManager.destroy();
      await windowManager.setPreventClose(false);
      await windowManager.destroy();
    }
  }

  @override
  void onWindowClose() {
    if (_quitting) return;
    unawaited(windowManager.hide());
  }

  @override
  void onTrayIconMouseDown() => unawaited(show());

  @override
  void onTrayIconRightMouseDown() => unawaited(trayManager.popUpContextMenu());

  @override
  void onTrayMenuItemClick(MenuItem menuItem) {
    switch (menuItem.key) {
      case _openKey:
        unawaited(show());
      case _quitKey:
        unawaited(quit());
      default:
        debugPrint('Unknown tray item ${menuItem.key}');
    }
  }

  @override
  void onClose() {
    trayManager.removeListener(this);
    windowManager.removeListener(this);
    super.onClose();
  }
}
