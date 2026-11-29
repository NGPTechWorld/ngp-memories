import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:laptop_app/core/services/desktop/folder_service.dart';
import 'package:laptop_app/core/services/settings/app_paths.dart';
import 'package:laptop_app/core/services/settings/settings_store.dart';
import 'package:laptop_app/data/entity/laptop_settings.dart';
import 'package:laptop_app/data/models/app_failure.dart';
import 'package:laptop_app/data/repos/settings_repository.dart';
import 'package:path/path.dart' as p;

class FakeFolders implements FolderService {
  String? picked;
  bool opens = true;
  final List<String> opened = [];

  @override
  Future<bool> openFolder(String path) async {
    opened.add(path);
    return opens;
  }

  @override
  Future<String?> pickFolder({String? initialPath, String? title}) async =>
      picked;
}

void main() {
  late Directory config;
  late FakeFolders folders;
  late ImpSettingsRepository repository;

  setUp(() async {
    config = await Directory.systemTemp.createTemp('laptop_settings');
    folders = FakeFolders();
    repository = ImpSettingsRepository(
      store: SettingsStore(config),
      paths: AppPaths(configDir: config, homeDir: p.join('home', 'mo')),
      folders: folders,
      laptopName: () => 'MO-LAPTOP',
    );
  });
  tearDown(() => config.delete(recursive: true));

  test('defaults: Pictures/NGP Memories, computer name, 47321, Arabic', () {
    expect(
      repository.defaults(),
      LaptopSettings(
        libraryPath: p.join('home', 'mo', 'Pictures', 'NGP Memories'),
        laptopName: 'MO-LAPTOP',
        port: 47321,
        languageCode: 'ar',
      ),
    );
  });

  test('first run has no settings; save then load round-trips', () async {
    expect((await repository.load()).data, isNull);
    final settings = repository.defaults().copyWith(port: 50000);
    expect((await repository.save(settings)).success, isTrue);
    expect((await repository.load()).data, settings);
    expect(Directory(config.path).listSync().map((e) => p.basename(e.path)), [
      'settings.json',
    ]);
  });

  test('an unreadable settings file reads as first run', () async {
    await File(p.join(config.path, 'settings.json')).writeAsString('{');
    final result = await repository.load();
    expect(result.success, isTrue);
    expect(result.data, isNull);
    await File(p.join(config.path, 'settings.json')).writeAsString('{"a":1}');
    expect((await repository.load()).data, isNull);
  });

  test('pick and open folder go through the folder service', () async {
    folders.picked = 'D:/Photos';
    expect((await repository.pickFolder()).data, 'D:/Photos');
    expect((await repository.openFolder('D:/Photos')).success, isTrue);
    folders.opens = false;
    final failed = await repository.openFolder('D:/Photos');
    expect(failed.failure!.code, FailureCode.openFolderFailed);
  });

  test('port validation', () {
    expect(LaptopSettings.isValidPort(47321), isTrue);
    expect(LaptopSettings.isValidPort(80), isFalse);
    expect(LaptopSettings.isValidPort(70000), isFalse);
    expect(LaptopSettings.isValidPort(null), isFalse);
  });
}
