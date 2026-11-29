import 'package:flutter_test/flutter_test.dart';
import 'package:get/get.dart';
import 'package:laptop_app/data/entity/gallery_item.dart';
import 'package:laptop_app/data/enums/gallery_enums.dart';
import 'package:laptop_app/data/enums/loading_state_enum.dart';
import 'package:laptop_app/data/models/app_failure.dart';
import 'package:laptop_app/features/gallery/gallery_controller.dart';
import 'package:memories_core/memories_core.dart';
import 'package:memories_server/memories_server.dart';

import '../support/fakes.dart';

void main() {
  late Fakes fakes;

  final beach = galleryItem(
    'beach.jpg',
    takenAt: DateTime.utc(2026, 11, 20, 10),
    albums: ['Trip'],
  );
  final clip = galleryItem(
    'clip.mp4',
    type: MediaType.video,
    takenAt: DateTime.utc(2026, 11, 22, 10),
    albums: ['Trip', 'Family'],
  );
  final old = galleryItem('old.JPG', takenAt: DateTime.utc(2025, 6, 15, 10));

  setUp(() async {
    fakes = registerFakes();
    await fakes.server.start(testSettings);
    fakes.gallery.library = [
      GalleryDevice(
        deviceId: 'd1',
        deviceName: 'Galaxy',
        platform: 'android',
        items: [beach, clip, old],
      ),
      GalleryDevice(
        deviceId: 'd2',
        deviceName: 'iPhone',
        platform: 'ios',
        items: [galleryItem('x.jpg', deviceId: 'd2')],
        isRemoved: true,
      ),
    ];
  });
  tearDown(Get.reset);

  Future<GalleryController> loaded() async {
    final controller = Get.put(GalleryController());
    await controller.load();
    return controller;
  }

  test('loads the devices; nothing selected yet', () async {
    final controller = await loaded();
    expect(controller.state.value, LoadingState.doneWithData);
    expect(controller.devices.map((d) => d.deviceName), ['Galaxy', 'iPhone']);
    expect(controller.device, isNull);
    expect(controller.groups, isEmpty);
  });

  test('empty library is the empty state', () async {
    fakes.gallery.library = [];
    final controller = await loaded();
    expect(controller.state.value, LoadingState.doneWithNoData);
  });

  test('a failure is the error state with its message', () async {
    fakes.gallery.failure = const AppFailure(FailureCode.serverNotRunning);
    final controller = await loaded();
    expect(controller.state.value, LoadingState.hasError);
    expect(controller.errorMessage.value, 'error_server_not_running');
  });

  test('by month: newest month first, after "all files"', () async {
    final controller = await loaded();
    controller.openDevice('d1');
    expect(controller.groups.map((g) => g.kind), [
      GalleryGroupKind.all,
      GalleryGroupKind.month,
      GalleryGroupKind.month,
    ]);
    expect(controller.groups[1].year, 2026);
    expect(controller.groups[1].month, 11);
    expect(controller.groups[1].items, [clip, beach]);
    expect(controller.groups[2].items, [old]);
    expect(controller.groups.first.items.length, 3);
  });

  test('by album: alphabetical, an item in two albums is in both, then '
      '"no album"', () async {
    final controller = await loaded();
    controller.openDevice('d1');
    controller.setGrouping(GalleryGrouping.album);
    expect(controller.groups.map((g) => g.album), [
      null,
      'Family',
      'Trip',
      null,
    ]);
    expect(controller.groups.last.kind, GalleryGroupKind.noAlbum);
    expect(controller.groups[2].items, [clip, beach]);
    expect(controller.groups.last.items, [old]);
  });

  test('grid: newest first, then filter and search by file name', () async {
    final controller = await loaded();
    controller.openDevice('d1');
    controller.openGroup(GalleryGroup.allKey);
    expect(controller.items, [clip, beach, old]);

    controller.setFilter(GalleryFilter.videos);
    expect(controller.items, [clip]);
    controller.setFilter(GalleryFilter.photos);
    expect(controller.items, [beach, old]);

    controller.setFilter(GalleryFilter.all);
    controller.setQuery('  OLD ');
    expect(controller.items, [old]);
    controller.setQuery('nothing');
    expect(controller.items, isEmpty);
  });

  test('back goes grid → groups → devices; switching grouping leaves the '
      'grid', () async {
    final controller = await loaded();
    controller.openDevice('d1');
    controller.openGroup(controller.groups[1].key);
    expect(controller.group, isNotNull);
    controller.setGrouping(GalleryGrouping.album);
    expect(controller.group, isNull);
    controller.openGroup(controller.groups[1].key);
    controller.back();
    expect(controller.group, isNull);
    expect(controller.device, isNotNull);
    controller.back();
    expect(controller.device, isNull);
  });

  test('reload keeps the selection while it still exists', () async {
    final controller = await loaded();
    controller.openDevice('d1');
    controller.openGroup(GalleryGroup.allKey);
    controller.setQuery('beach');
    await controller.load();
    expect(controller.items, [beach]);
    fakes.gallery.library = [fakes.gallery.library.last];
    await controller.load();
    expect(controller.device, isNull);
  });

  test('a verified upload reloads the gallery quietly', () async {
    final controller = await loaded();
    final before = fakes.gallery.loads;
    fakes.server.eventsController.add(
      const ServerEvent(type: ServerEventType.verified, deviceId: 'd1'),
    );
    await Future<void>.delayed(GalleryController.reloadDelay * 2);
    expect(fakes.gallery.loads, before + 1);
    expect(controller.state.value, LoadingState.doneWithData);
  });

  test('open and show in folder; a failure becomes a message', () async {
    final controller = await loaded();
    await controller.openInDefaultApp(beach);
    await controller.showInFolder(beach);
    expect(fakes.gallery.opened, [beach.absolutePath]);
    expect(fakes.gallery.revealed, [beach.absolutePath]);
    expect(controller.message.value, isNull);
    fakes.gallery.actionsSucceed = false;
    await controller.openInDefaultApp(beach);
    expect(controller.message.value, 'error_open_file');
  });
}
