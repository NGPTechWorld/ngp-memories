import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:laptop_app/core/services/desktop/startup_service.dart';

import '../../../support/fakes.dart';

void main() {
  late Directory dir;
  late FakeStartupRegistry registry;

  setUp(() {
    dir = Directory.systemTemp.createTempSync('ngp_startup_test');
    registry = FakeStartupRegistry();
  });

  tearDown(() => dir.deleteSync(recursive: true));

  StartupService create({String exe = r'C:\Apps\laptop_app.exe'}) =>
      StartupService(
        registry: registry,
        marker: File('${dir.path}/marker'),
        executable: exe,
        isSupported: true,
        isPackaged: false,
      );

  test('the first launch turns it on, hidden in the tray', () async {
    final service = create();
    await service.init();

    expect(registry.command, r'"C:\Apps\laptop_app.exe" --autostart');
    expect(service.enabled.value, isTrue);
  });

  test('once turned off, a later launch keeps it off', () async {
    await create().init();
    expect(await create().setEnabled(false), isTrue);

    final later = create();
    await later.init();

    expect(registry.command, isNull);
    expect(later.enabled.value, isFalse);
  });

  test('a moved app updates the saved command to the running copy', () async {
    await create().init();

    final moved = create(exe: r'D:\New\laptop_app.exe');
    await moved.init();

    expect(registry.command, r'"D:\New\laptop_app.exe" --autostart');
    expect(moved.enabled.value, isTrue);
  });

  test('a refused change reports false and keeps the real state', () async {
    final service = create();
    await service.init();
    registry.failWrites = true;

    expect(await service.setEnabled(false), isFalse);
    expect(service.enabled.value, isTrue);
  });

  test('does nothing where it is not supported', () async {
    final service = StartupService(
      registry: registry,
      marker: File('${dir.path}/marker'),
      executable: 'x',
      isSupported: false,
      isPackaged: false,
    );
    await service.init();

    expect(registry.command, isNull);
    expect(await service.setEnabled(true), isFalse);
  });

  test('a Store install never touches the Run key', () async {
    final opened = <Uri>[];
    final service = StartupService(
      registry: registry,
      marker: File('${dir.path}/marker'),
      executable: 'C:/Program Files/WindowsApps/NGP/laptop_app.exe',
      isSupported: true,
      isPackaged: true,
      openUri: (uri) async {
        opened.add(uri);
        return true;
      },
    );
    await service.init();

    expect(service.isSupported, isFalse);
    expect(registry.command, isNull);
    expect(await service.setEnabled(true), isFalse);
    expect(await service.openWindowsStartupSettings(), isTrue);
    expect(opened.single.toString(), 'ms-settings:startupapps');
  });
}
