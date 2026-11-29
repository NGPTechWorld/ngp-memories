import 'dart:io';

import 'package:memories_core/memories_core.dart';
import 'package:memories_server/memories_server.dart';
import 'package:test/test.dart';

void main() {
  late Directory root;
  late LibraryLayout layout;

  setUp(() async {
    root = await Directory.systemTemp.createTemp('layout');
    layout = LibraryLayout(root);
  });
  tearDown(() => root.delete(recursive: true));

  MediaItem photo(String name) => MediaItem(
    localId: name,
    sha256: 'a' * 64,
    size: 1,
    type: MediaType.photo,
    takenAt: DateTime.utc(2026, 11, 26, 22),
    originalFilename: name,
  );

  test('internal folders live under .ngp', () {
    expect(layout.partialFile('f' * 64).path, endsWith('${'f' * 64}.part'));
    expect(layout.partialFile('f' * 64).path, contains('.ngp'));
    expect(layout.albumsFile.path, endsWith('albums.json'));
  });

  test('destination is device/yyyy/mm/name using the local month', () async {
    final file = await layout.reserveDestination(
      deviceName: 'Phone A',
      item: MediaItem(
        localId: 'x',
        sha256: 'a' * 64,
        size: 1,
        type: MediaType.photo,
        takenAt: DateTime.utc(2026, 11, 30, 22),
        originalFilename: 'IMG_1.jpg',
      ),
      toLocal: (utc) => utc.add(const Duration(hours: 3)),
    );
    expect(layout.relativePath(file), 'Phone A/2026/12/IMG_1.jpg');
  });

  test('collisions get (2), (3) before the extension', () async {
    final first = await layout.reserveDestination(
      deviceName: 'Phone A',
      item: photo('IMG.jpg'),
    );
    await first.parent.create(recursive: true);
    await first.writeAsString('x');
    final second = await layout.reserveDestination(
      deviceName: 'Phone A',
      item: photo('IMG.jpg'),
    );
    await second.writeAsString('y');
    final third = await layout.reserveDestination(
      deviceName: 'Phone A',
      item: photo('IMG.jpg'),
    );
    expect(layout.relativePath(second), endsWith('IMG (2).jpg'));
    expect(layout.relativePath(third), endsWith('IMG (3).jpg'));
  });

  test('unsafe characters in names are replaced', () async {
    final file = await layout.reserveDestination(
      deviceName: 'Phone/../A',
      item: photo('a:b?.jpg'),
    );
    expect(layout.relativePath(file), isNot(contains('..')));
    expect(file.path, startsWith(root.path));
    expect(layout.relativePath(file), endsWith('a_b_.jpg'));
  });

  test('backslashes cannot escape the library root on Windows', () async {
    final file = await layout.reserveDestination(
      deviceName: r'\Windows',
      item: MediaItem(
        localId: 'bs',
        sha256: 'a' * 64,
        size: 1,
        type: MediaType.photo,
        takenAt: DateTime.utc(2026, 11, 26, 22),
        originalFilename: r'a\b.jpg',
      ),
      toLocal: (utc) => utc,
    );
    expect(file.path, startsWith(root.path));
    expect(layout.relativePath(file), '_Windows/2026/11/a_b.jpg');
    expect(layout.relativePath(file), isNot(contains('..')));
  });

  test('trailing dots and spaces are removed from names', () async {
    final file = await layout.reserveDestination(
      deviceName: 'Phone A',
      item: photo('IMG.jpg. . '),
    );
    expect(layout.relativePath(file), endsWith('/IMG.jpg'));
  });

  group('Windows reserved names', () {
    for (final name in [
      'CON',
      'con',
      'PRN',
      'AUX',
      'NUL',
      'nul.txt',
      'COM1',
      'com9.jpg',
      'LPT1',
      'Lpt9.mp4',
      'CON ',
    ]) {
      test('"$name" gets a _ prefix', () async {
        final file = await layout.reserveDestination(
          deviceName: name,
          item: photo(name),
          toLocal: (utc) => utc,
        );
        final parts = layout.relativePath(file).split('/');
        expect(parts.first, startsWith('_'));
        expect(parts.last, startsWith('_'));
        expect(file.path, startsWith(root.path));
      });
    }

    test('names that only start like a reserved one are kept', () async {
      final file = await layout.reserveDestination(
        deviceName: 'Console',
        item: photo('COM10.jpg'),
        toLocal: (utc) => utc,
      );
      expect(layout.relativePath(file), 'Console/2026/11/COM10.jpg');
    });
  });

  test('a device named .ngp cannot land in the internal folder', () async {
    final file = await layout.reserveDestination(
      deviceName: '.ngp',
      item: photo('.hidden.jpg'),
      toLocal: (utc) => utc,
    );
    expect(layout.relativePath(file), '_.ngp/2026/11/_.hidden.jpg');
  });
}
