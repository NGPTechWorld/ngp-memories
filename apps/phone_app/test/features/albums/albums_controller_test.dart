import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:get/get.dart';
import 'package:phone_app/core/services/settings/album_filter.dart';
import 'package:phone_app/core/translations/app_translation.dart';
import 'package:phone_app/data/enums/loading_state_enum.dart';
import 'package:phone_app/data/repos/library_repository.dart';
import 'package:phone_app/features/albums/albums_controller.dart';
import 'package:phone_app/features/settings/settings_controller.dart';

import '../../support/fakes.dart';
import '../../support/feature_fakes.dart';

void main() {
  late FeatureFakes fakes;
  late Directory dir;
  late FakeGallery gallery;

  setUpAll(loadTranslations);
  setUp(() async {
    Get.testMode = true;
    AppTranslations.activate('en');
    fakes = FeatureFakes();
    dir = await Directory.systemTemp.createTemp('albums');
    gallery = FakeGallery(dir)
      ..add('a', [1], inAlbums: ['Camera'])
      ..add('b', [2], inAlbums: ['WhatsApp'])
      ..add('c', [3], inAlbums: ['WhatsApp']);
    Get.put<LibraryRepository>(
      ImpLibraryRepository(gallery: gallery, hashCache: MemoryHashCache()),
    );
  });
  tearDown(() async {
    Get.reset();
    await dir.delete(recursive: true);
  });

  Future<AlbumsController> open() async {
    final controller = AlbumsController();
    Get.put(controller);
    await controller.load();
    return controller;
  }

  test('lists albums and starts from the saved choice', () async {
    await fakes.settings.setAlbumFilter(
      const AlbumFilter(mode: AlbumFilterMode.except, albums: {'WhatsApp'}),
    );
    final controller = await open();
    expect(controller.state.value, LoadingState.doneWithData);
    expect(controller.albums.map((a) => a.name), ['WhatsApp', 'Camera']);
    expect(controller.mode.value, AlbumFilterMode.except);
    expect(controller.selected, {'WhatsApp'});
  });

  test('"only" with nothing chosen cannot be saved', () async {
    final controller = await open();
    controller.setMode(AlbumFilterMode.only);
    expect(controller.canSave, isFalse);
    await controller.save();
    expect(fakes.settings.albumFilter.value, AlbumFilter.all);

    controller.toggle('Camera');
    expect(controller.canSave, isTrue);
  });

  testWidgets(
    'save stores the choice and drops albums no longer on the phone',
    (tester) async {
      await pumpRouter(tester, lang: 'en');
      await fakes.settings.setAlbumFilter(
        const AlbumFilter(mode: AlbumFilterMode.only, albums: {'Old album'}),
      );
      final controller = await tester.runAsync(open);
      expect(controller!.canSave, isFalse);
      controller.toggle('Camera');
      await controller.save();
      expect(
        fakes.settings.albumFilter.value,
        const AlbumFilter(mode: AlbumFilterMode.only, albums: {'Camera'}),
      );
    },
  );

  test('back to all forgets the chosen albums', () async {
    await fakes.settings.setAlbumFilter(
      const AlbumFilter(mode: AlbumFilterMode.only, albums: {'Camera'}),
    );
    final controller = await open();
    controller.setMode(AlbumFilterMode.all);
    await controller.save();
    expect(fakes.settings.albumFilter.value, AlbumFilter.all);
  });

  test('settings summary follows the choice', () async {
    await fakes.settings.setLanguage('en');
    final settings = SettingsController(isIOS: false);
    expect(settings.albumsSummary, 'All photos and videos');
    await fakes.settings.setAlbumFilter(
      const AlbumFilter(mode: AlbumFilterMode.except, albums: {'A', 'B'}),
    );
    expect(settings.albumsSummary, 'All except chosen albums (2)');
    await fakes.settings.setAlbumFilter(
      const AlbumFilter(mode: AlbumFilterMode.only, albums: {'A'}),
    );
    expect(settings.albumsSummary, 'Only chosen albums (1)');
  });
}
