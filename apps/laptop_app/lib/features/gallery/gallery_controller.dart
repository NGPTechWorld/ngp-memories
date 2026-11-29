import 'dart:async';

import 'package:get/get.dart';
import 'package:memories_server/memories_server.dart';

import 'package:laptop_app/core/utils/clock.dart';
import 'package:laptop_app/core/utils/string_manager.dart';
import 'package:laptop_app/data/entity/gallery_item.dart';
import 'package:laptop_app/data/entity/server_status.dart';
import 'package:laptop_app/data/enums/gallery_enums.dart';
import 'package:laptop_app/data/enums/loading_state_enum.dart';
import 'package:laptop_app/data/repos/gallery_repository.dart';
import 'package:laptop_app/data/repos/server_repository.dart';

enum GalleryGroupKind { all, month, album, noAlbum }

/// One album or month of a phone's files (or all of them), newest first.
class GalleryGroup {
  const GalleryGroup({
    required this.key,
    required this.kind,
    required this.items,
    this.album,
    this.year,
    this.month,
  });

  static const allKey = '\u0000all';
  static const noAlbumKey = '\u0000none';

  final String key;
  final GalleryGroupKind kind;
  final List<GalleryItem> items;
  final String? album;

  /// Local year and month, for [GalleryGroupKind.month].
  final int? year;
  final int? month;
}

/// The in-app gallery: phone → album or month → grid → viewer. Only verified files are listed;
/// the grid is filtered by type and searched by file name.
class GalleryController extends GetxController {
  final GalleryRepository _gallery = Get.find<GalleryRepository>();
  final ServerRepository _server = Get.find<ServerRepository>();
  final Clock _clock = Get.find<Clock>();

  /// Uploads verify in bursts; one quiet reload after the burst settles.
  static const reloadDelay = Duration(milliseconds: 300);

  final Rx<LoadingState> state = LoadingState.idle.obs;

  /// The failure's translation key; the page translates it.
  final RxnString errorMessage = RxnString();

  /// A translated message for the page to show once (snack bar).
  final RxnString message = RxnString();

  final RxList<GalleryDevice> devices = <GalleryDevice>[].obs;
  final RxnString deviceId = RxnString();
  final Rx<GalleryGrouping> grouping = GalleryGrouping.month.obs;
  final RxnString groupKey = RxnString();
  final RxString query = ''.obs;
  final Rx<GalleryFilter> filter = GalleryFilter.all.obs;

  /// The selected phone's groups; empty while no phone is selected.
  final RxList<GalleryGroup> groups = <GalleryGroup>[].obs;

  /// The grid: the selected group, filtered and searched.
  final RxList<GalleryItem> items = <GalleryItem>[].obs;

  StreamSubscription<ServerEvent>? _events;
  StreamSubscription<ServerStatus?>? _statusChanges;
  Timer? _reload;

  DateTime get now => _clock.now();

  GalleryDevice? get device =>
      devices.firstWhereOrNull((d) => d.deviceId == deviceId.value);

  GalleryGroup? get group =>
      groups.firstWhereOrNull((g) => g.key == groupKey.value);

  @override
  void onInit() {
    super.onInit();
    _events = _server.events.listen((event) {
      if (event.type != ServerEventType.verified &&
          event.type != ServerEventType.removed) {
        return;
      }
      _reload?.cancel();
      _reload = Timer(reloadDelay, () => load(quiet: true));
    });
    _statusChanges = _server.statusChanges.listen((_) => load());
    load();
  }

  /// With [quiet], the current view stays on screen while it reloads.
  Future<void> load({bool quiet = false}) async {
    if (!quiet || state.value != LoadingState.doneWithData) {
      state.value = LoadingState.loading;
    }
    final result = await _gallery.load();
    if (!result.success) {
      devices.clear();
      _recompute();
      errorMessage.value =
          result.failure?.messageKey ?? StringManager.errorGeneric;
      state.value = LoadingState.hasError;
      return;
    }
    errorMessage.value = null;
    devices.assignAll(result.data!);
    if (device == null) {
      deviceId.value = null;
      groupKey.value = null;
    }
    _recompute();
    if (group == null) groupKey.value = null;
    state.value = devices.isEmpty
        ? LoadingState.doneWithNoData
        : LoadingState.doneWithData;
  }

  void openDevice(String id) {
    deviceId.value = id;
    groupKey.value = null;
    query.value = '';
    _recompute();
  }

  void openGroup(String key) {
    groupKey.value = key;
    _recomputeItems();
  }

  void back() {
    if (groupKey.value != null) {
      groupKey.value = null;
    } else {
      deviceId.value = null;
    }
    query.value = '';
    _recompute();
  }

  void setGrouping(GalleryGrouping value) {
    if (grouping.value == value) return;
    grouping.value = value;
    groupKey.value = null;
    _recompute();
  }

  void setQuery(String value) {
    query.value = value;
    _recomputeItems();
  }

  void setFilter(GalleryFilter value) {
    filter.value = value;
    _recomputeItems();
  }

  Future<void> openInDefaultApp(GalleryItem item) async {
    final result = await _gallery.openInDefaultApp(item);
    if (!result.success) message.value = result.getErrorMessage();
  }

  Future<void> showInFolder(GalleryItem item) async {
    final result = await _gallery.showInFolder(item);
    if (!result.success) message.value = result.getErrorMessage();
  }

  void _recompute() {
    final selected = device;
    groups.assignAll(
      selected == null ? const [] : _groupsOf(selected.items, grouping.value),
    );
    _recomputeItems();
  }

  void _recomputeItems() {
    final source = group?.items ?? const <GalleryItem>[];
    final needle = query.value.trim().toLowerCase();
    items.assignAll([
      for (final item in source)
        if (_matchesFilter(item) &&
            (needle.isEmpty ||
                item.fileName.toLowerCase().contains(needle) ||
                item.relativePath
                    .split('/')
                    .last
                    .toLowerCase()
                    .contains(needle)))
          item,
    ]);
  }

  bool _matchesFilter(GalleryItem item) => switch (filter.value) {
    GalleryFilter.all => true,
    GalleryFilter.photos => !item.isVideo,
    GalleryFilter.videos => item.isVideo,
  };

  static List<GalleryGroup> _groupsOf(
    List<GalleryItem> all,
    GalleryGrouping grouping,
  ) {
    final sorted = [...all]..sort((a, b) => b.takenAt.compareTo(a.takenAt));
    final groups = <GalleryGroup>[
      GalleryGroup(
        key: GalleryGroup.allKey,
        kind: GalleryGroupKind.all,
        items: sorted,
      ),
    ];
    switch (grouping) {
      case GalleryGrouping.month:
        final byMonth = <(int, int), List<GalleryItem>>{};
        for (final item in sorted) {
          final local = item.takenAt.toLocal();
          (byMonth[(local.year, local.month)] ??= []).add(item);
        }
        // Items are newest first, so the months come out newest first too.
        for (final MapEntry(key: (year, month), :value) in byMonth.entries) {
          groups.add(
            GalleryGroup(
              key: '$year-$month',
              kind: GalleryGroupKind.month,
              items: value,
              year: year,
              month: month,
            ),
          );
        }
      case GalleryGrouping.album:
        final byAlbum = <String, List<GalleryItem>>{};
        final noAlbum = <GalleryItem>[];
        for (final item in sorted) {
          if (item.albums.isEmpty) noAlbum.add(item);
          for (final album in item.albums) {
            (byAlbum[album] ??= []).add(item);
          }
        }
        final names = byAlbum.keys.toList()
          ..sort((a, b) => a.toLowerCase().compareTo(b.toLowerCase()));
        for (final name in names) {
          groups.add(
            GalleryGroup(
              key: 'album:$name',
              kind: GalleryGroupKind.album,
              items: byAlbum[name]!,
              album: name,
            ),
          );
        }
        if (noAlbum.isNotEmpty) {
          groups.add(
            GalleryGroup(
              key: GalleryGroup.noAlbumKey,
              kind: GalleryGroupKind.noAlbum,
              items: noAlbum,
            ),
          );
        }
    }
    return groups;
  }

  @override
  void onClose() {
    _reload?.cancel();
    _events?.cancel();
    _statusChanges?.cancel();
    super.onClose();
  }
}
