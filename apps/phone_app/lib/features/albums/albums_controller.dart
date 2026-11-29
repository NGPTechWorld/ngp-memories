import 'package:get/get.dart';

import '/core/services/gallery/gallery_service.dart';
import '/core/services/settings/album_filter.dart';
import '/core/services/settings/app_settings_service.dart';
import '/core/utils/helper/format_helper.dart';
import '/core/utils/string_manager.dart';
import '/data/enums/loading_state_enum.dart';
import '/data/repos/library_repository.dart';

/// Which albums the backup takes. Nothing is saved until the user taps Save.
class AlbumsController extends GetxController {
  final LibraryRepository _library = Get.find<LibraryRepository>();
  final AppSettingsService _settings = Get.find<AppSettingsService>();

  final Rx<LoadingState> state = LoadingState.idle.obs;
  final RxList<GalleryAlbum> albums = <GalleryAlbum>[].obs;
  final RxnString errorMessage = RxnString();
  final Rx<AlbumFilterMode> mode = AlbumFilterMode.all.obs;
  final RxSet<String> selected = <String>{}.obs;

  String get _lang => _settings.languageCode.value;

  @override
  void onInit() {
    super.onInit();
    final saved = _settings.albumFilter.value;
    mode.value = saved.mode;
    selected.assignAll(saved.albums);
    load();
  }

  Future<void> load() async {
    state.value = LoadingState.loading;
    errorMessage.value = null;
    final result = await _library.albums();
    if (!result.success) {
      errorMessage.value = result.failure!.messageKey.tr;
      state.value = LoadingState.hasError;
      return;
    }
    albums.assignAll(result.data!);
    state.value = albums.isEmpty
        ? LoadingState.doneWithNoData
        : LoadingState.doneWithData;
  }

  void setMode(AlbumFilterMode value) => mode.value = value;

  void toggle(String album) {
    if (!selected.remove(album)) selected.add(album);
  }

  bool get showsAlbums => mode.value != AlbumFilterMode.all;

  /// "Only" with nothing chosen would back up nothing at all.
  bool get needsSelection =>
      mode.value == AlbumFilterMode.only && _chosen.isEmpty;

  bool get canSave => !needsSelection;

  /// The chosen albums that still exist on the phone (a deleted album is dropped on save).
  Set<String> get _chosen {
    if (state.value != LoadingState.doneWithData &&
        state.value != LoadingState.doneWithNoData) {
      return {...selected};
    }
    final names = {for (final album in albums) album.name};
    return selected.where(names.contains).toSet();
  }

  String countLabel(GalleryAlbum album) => StringManager.albumCount.trParams({
    'count': formatCount(album.count, _lang),
  });

  String get pickLabel => mode.value == AlbumFilterMode.only
      ? StringManager.albumsPickOnly.tr
      : StringManager.albumsPickExcept.tr;

  Future<void> save() async {
    if (!canSave) return;
    await _settings.setAlbumFilter(
      AlbumFilter(
        mode: mode.value,
        albums: mode.value == AlbumFilterMode.all ? const {} : _chosen,
      ),
    );
    Get.back();
  }
}
