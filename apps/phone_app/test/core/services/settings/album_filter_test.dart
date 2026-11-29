import 'package:flutter_test/flutter_test.dart';
import 'package:phone_app/core/services/cache/cache_keys.dart';
import 'package:phone_app/core/services/settings/album_filter.dart';
import 'package:phone_app/core/services/settings/app_settings_service.dart';

import '../../../support/fakes.dart';

void main() {
  group('AlbumFilter.includes', () {
    const only = AlbumFilter(mode: AlbumFilterMode.only, albums: {'A', 'B'});
    const except = AlbumFilter(mode: AlbumFilterMode.except, albums: {'X'});

    test('all takes everything', () {
      expect(AlbumFilter.all.includes(const []), isTrue);
      expect(AlbumFilter.all.includes(const ['X']), isTrue);
      expect(AlbumFilter.all.isActive, isFalse);
    });

    test('only takes assets in at least one chosen album', () {
      expect(only.includes(const ['A']), isTrue);
      expect(only.includes(const ['C', 'B']), isTrue);
      expect(only.includes(const ['C']), isFalse);
      expect(only.includes(const []), isFalse);
      expect(only.isActive, isTrue);
    });

    test('except leaves out any asset in an excluded album', () {
      expect(except.includes(const ['A']), isTrue);
      expect(except.includes(const []), isTrue);
      expect(except.includes(const ['A', 'X']), isFalse);
      expect(except.isActive, isTrue);
    });

    test('except with nothing chosen behaves as all', () {
      const empty = AlbumFilter(mode: AlbumFilterMode.except);
      expect(empty.isActive, isFalse);
      expect(empty.includes(const ['X']), isTrue);
    });
  });

  test('settings save and load the album choice', () async {
    final cache = MemoryCacheService();
    final settings = AppSettingsService(cache)..load();
    expect(settings.albumFilter.value, AlbumFilter.all);

    await settings.setAlbumFilter(
      const AlbumFilter(mode: AlbumFilterMode.except, albums: {'B', 'A'}),
    );
    expect(cache.values[kAlbumFilterMode], 'except');
    expect(cache.values[kAlbumFilterAlbums], ['A', 'B']);

    final reloaded = AppSettingsService(cache)..load();
    expect(
      reloaded.albumFilter.value,
      const AlbumFilter(mode: AlbumFilterMode.except, albums: {'A', 'B'}),
    );
  });

  test('an unknown stored mode falls back to all', () {
    final cache = MemoryCacheService()
      ..values[kAlbumFilterMode] = 'weird'
      ..values[kAlbumFilterAlbums] = 'not a list';
    final settings = AppSettingsService(cache)..load();
    expect(settings.albumFilter.value, AlbumFilter.all);
  });
}
