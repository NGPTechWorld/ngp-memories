import 'dart:typed_data';

import 'package:get/get.dart';
import 'package:memories_core/memories_core.dart';

import '/core/routes/app_routes.dart';
import '/core/services/gallery/gallery_service.dart';
import '/core/services/settings/app_settings_service.dart';
import '/core/utils/helper/date_helper.dart';
import '/core/utils/helper/format_helper.dart';
import '/core/utils/string_manager.dart';
import '/data/entity/laptop_file_entity.dart';
import '/data/enums/loading_state_enum.dart';
import '/data/repos/laptop_files_repository.dart';
import '/data/repos/pairing_repository.dart';
import '/features/widgets/status_chip.dart';

enum LaptopFilesFilter { all, photos, videos, pending, excluded }

/// The files of one calendar month (local time), newest first.
class FilesMonthGroup {
  const FilesMonthGroup({required this.label, required this.files});

  final String label;
  final List<LaptopFileEntity> files;
}

/// "What's on the laptop": this phone's files on the laptop and on the phone.
class LaptopFilesController extends GetxController {
  final LaptopFilesRepository _repo = Get.find<LaptopFilesRepository>();
  final PairingRepository _pairing = Get.find<PairingRepository>();
  final AppSettingsService _settings = Get.find<AppSettingsService>();

  final Rx<LoadingState> state = LoadingState.idle.obs;
  final RxList<LaptopFileEntity> files = <LaptopFileEntity>[].obs;
  final Rx<GalleryAccess> access = GalleryAccess.full.obs;
  final RxnString errorMessage = RxnString();
  final RxBool needsPairing = false.obs;
  final RxString query = ''.obs;
  final Rx<LaptopFilesFilter> filter = LaptopFilesFilter.all.obs;

  final Map<String, Future<Uint8List?>> _thumbnails = {};

  String get _lang => _settings.languageCode.value;

  @override
  void onInit() {
    super.onInit();
    load();
  }

  Future<void> load() async {
    state.value = LoadingState.loading;
    errorMessage.value = null;
    needsPairing.value = false;
    final result = await _repo.load();
    if (!result.success) {
      final failure = result.failure!;
      errorMessage.value = failure.messageKey.tr;
      needsPairing.value = failure.needsPairing;
      state.value = LoadingState.hasError;
      return;
    }
    files.assignAll(result.data!.files);
    access.value = result.data!.access;
    _thumbnails.clear();
    state.value = files.isEmpty
        ? LoadingState.doneWithNoData
        : LoadingState.doneWithData;
  }

  void setQuery(String value) => query.value = value;

  void setFilter(LaptopFilesFilter value) => filter.value = value;

  bool get showsLimitedNote => access.value != GalleryAccess.full;

  /// The filter chips to show: "left out" only when the album choice leaves something out.
  List<LaptopFilesFilter> get filters => [
    for (final value in LaptopFilesFilter.values)
      if (value != LaptopFilesFilter.excluded ||
          files.any((file) => file.status == LaptopFileStatus.excluded))
        value,
  ];

  bool _matches(LaptopFileEntity file) {
    final passes = switch (filter.value) {
      LaptopFilesFilter.all => true,
      LaptopFilesFilter.photos => file.type == MediaType.photo,
      LaptopFilesFilter.videos => file.type == MediaType.video,
      LaptopFilesFilter.pending => file.status == LaptopFileStatus.pending,
      LaptopFilesFilter.excluded => file.status == LaptopFileStatus.excluded,
    };
    if (!passes) return false;
    final text = query.value.trim().toLowerCase();
    return text.isEmpty || file.filename.toLowerCase().contains(text);
  }

  /// The visible files by month, newest month and newest file first.
  List<FilesMonthGroup> get groups {
    final visible = files.where(_matches).toList()
      ..sort((a, b) => b.takenAt.compareTo(a.takenAt));
    final groups = <FilesMonthGroup>[];
    DateTime? month;
    for (final file in visible) {
      final local = file.takenAt.toLocal();
      final current = DateTime(local.year, local.month);
      if (current != month) {
        month = current;
        groups.add(
          FilesMonthGroup(label: formatMonth(current, _lang), files: []),
        );
      }
      groups.last.files.add(file);
    }
    return groups;
  }

  /// Files exist, but the filter or the search hides all of them.
  bool get hasNoMatch => files.isNotEmpty && !files.any(_matches);

  String statusLabel(LaptopFileStatus status) => switch (status) {
    LaptopFileStatus.verified => StringManager.fileStatusVerified,
    LaptopFileStatus.pending => StringManager.fileStatusPending,
    LaptopFileStatus.excluded => StringManager.fileStatusExcluded,
    LaptopFileStatus.laptopOnly => StringManager.fileStatusLaptopOnly,
    LaptopFileStatus.savedNotVisible => StringManager.fileStatusSavedNotVisible,
  }.tr;

  CardTone statusTone(LaptopFileStatus status) => switch (status) {
    LaptopFileStatus.verified => CardTone.verified,
    LaptopFileStatus.pending || LaptopFileStatus.excluded => CardTone.pending,
    LaptopFileStatus.laptopOnly ||
    LaptopFileStatus.savedNotVisible => CardTone.copying,
  };

  String filterLabel(LaptopFilesFilter value) => switch (value) {
    LaptopFilesFilter.all => StringManager.filesFilterAll,
    LaptopFilesFilter.photos => StringManager.filesFilterPhotos,
    LaptopFilesFilter.videos => StringManager.filesFilterVideos,
    LaptopFilesFilter.pending => StringManager.filesFilterPending,
    LaptopFilesFilter.excluded => StringManager.filesFilterExcluded,
  }.tr;

  String dateLabel(LaptopFileEntity file) =>
      formatDateTime(file.takenAt.toLocal(), _lang);

  String sizeLabel(LaptopFileEntity file) {
    final parts = sizeParts(file.size, _lang);
    final key = switch (parts.unit) {
      SizeUnit.bytes => StringManager.sizeBytes,
      SizeUnit.kb => StringManager.sizeKB,
      SizeUnit.mb => StringManager.sizeMB,
      SizeUnit.gb => StringManager.sizeGB,
    };
    return key.trParams({'n': parts.number});
  }

  /// A local preview, or null for files no longer on the phone (they get a placeholder icon).
  /// Asked once per file per load.
  Future<Uint8List?>? thumbnail(LaptopFileEntity file) {
    if (!file.onPhone) return null;
    return _thumbnails[file.localId] ??= _repo
        .thumbnail(file.localId)
        .then((result) => result.data);
  }

  /// Clears the pairing and goes back to the QR scan, saying why.
  Future<void> pairAgain() async {
    final reason = errorMessage.value;
    await _pairing.unpair();
    Get.offAllNamed(AppRoutes.onboardingRoute, arguments: reason);
  }
}
