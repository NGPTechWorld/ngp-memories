import 'package:flutter_test/flutter_test.dart';
import 'package:get/get.dart';
import 'package:memories_core/memories_core.dart';
import 'package:phone_app/core/services/gallery/gallery_service.dart';
import 'package:phone_app/core/translations/app_translation.dart';
import 'package:phone_app/data/entity/laptop_file_entity.dart';
import 'package:phone_app/data/enums/loading_state_enum.dart';
import 'package:phone_app/data/models/app_failure.dart';
import 'package:phone_app/data/models/app_response.dart';
import 'package:phone_app/data/repos/laptop_files_repository.dart';
import 'package:phone_app/features/laptop_files/laptop_files_controller.dart';
import 'package:phone_app/features/widgets/status_chip.dart';

import '../../support/feature_fakes.dart';
import '../../support/laptop_files_fakes.dart';

void main() {
  late FeatureFakes fakes;
  late FakeLaptopFilesRepository repo;

  setUpAll(loadTranslations);
  setUp(() {
    Get.testMode = true;
    AppTranslations.activate('ar');
    fakes = FeatureFakes();
    repo = FakeLaptopFilesRepository();
    Get.put<LaptopFilesRepository>(repo);
  });
  tearDown(Get.reset);

  void serve(List<LaptopFileEntity> files, {GalleryAccess? access}) =>
      repo.next = AppResponse.ok(
        LaptopFilesEntity(files: files, access: access ?? GalleryAccess.full),
      );

  test('groups by month, newest first, newest file first', () async {
    serve([
      laptopFile('old', takenAt: DateTime.utc(2026, 9, 2, 10)),
      laptopFile('nov1', takenAt: DateTime.utc(2026, 11, 1, 10)),
      laptopFile('nov20', takenAt: DateTime.utc(2026, 11, 20, 10)),
    ]);
    final controller = LaptopFilesController();
    await controller.load();
    expect(controller.state.value, LoadingState.doneWithData);
    final groups = controller.groups;
    expect(groups, hasLength(2));
    expect(groups.first.files.map((f) => f.localId), ['nov20', 'nov1']);
    expect(groups.last.files.single.localId, 'old');
    expect(groups.first.label, contains('٢٠٢٦'));
  });

  test('filters and search', () async {
    serve([
      laptopFile('p1', filename: 'IMG_Beach.jpg'),
      laptopFile('v1', type: MediaType.video, filename: 'VID_party.mp4'),
      laptopFile('p2', status: LaptopFileStatus.pending),
      laptopFile('p3', status: LaptopFileStatus.laptopOnly),
    ]);
    final controller = LaptopFilesController();
    await controller.load();
    List<String> shown() => [
      for (final g in controller.groups)
        for (final f in g.files) f.localId,
    ];
    expect(shown(), hasLength(4));
    controller.setFilter(LaptopFilesFilter.photos);
    expect(shown(), unorderedEquals(['p1', 'p2', 'p3']));
    controller.setFilter(LaptopFilesFilter.videos);
    expect(shown(), ['v1']);
    controller.setFilter(LaptopFilesFilter.pending);
    expect(shown(), ['p2']);
    controller.setFilter(LaptopFilesFilter.all);
    controller.setQuery('beach');
    expect(shown(), ['p1']);
    controller.setQuery('nothing-like-this');
    expect(shown(), isEmpty);
    expect(controller.hasNoMatch, isTrue);
  });

  test('status labels and tones', () {
    final controller = LaptopFilesController();
    expect(
      controller.statusLabel(LaptopFileStatus.verified),
      'محفوظ ومتحقَّق منه',
    );
    expect(controller.statusLabel(LaptopFileStatus.pending), 'بانتظار النسخ');
    expect(
      controller.statusLabel(LaptopFileStatus.laptopOnly),
      'على الحاسوب فقط',
    );
    expect(controller.statusTone(LaptopFileStatus.verified), CardTone.verified);
    expect(controller.statusTone(LaptopFileStatus.pending), CardTone.pending);
  });

  test('date on the 12-hour clock and a readable size', () async {
    final controller = LaptopFilesController();
    final file = laptopFile(
      'p',
      takenAt: DateTime(2026, 11, 20, 21).toUtc(),
      size: 1572864,
    );
    expect(controller.dateLabel(file), endsWith('٩:٠٠ م'));
    expect(controller.sizeLabel(file), '١.٥ م.ب');
    await fakes.settings.setLanguage('en');
    AppTranslations.activate('en');
    expect(controller.dateLabel(file), 'Nov 20, 2026 9:00 PM');
    expect(controller.sizeLabel(file), '1.5 MB');
    expect(controller.sizeLabel(laptopFile('k', size: 900)), '900 B');
  });

  test('empty library is the empty state', () async {
    final controller = LaptopFilesController();
    await controller.load();
    expect(controller.state.value, LoadingState.doneWithNoData);
  });

  test('laptop not found shows the brand copy and retries', () async {
    repo.next = const AppResponse.fail(AppFailure(FailureKind.laptopNotFound));
    final controller = LaptopFilesController();
    await controller.load();
    expect(controller.state.value, LoadingState.hasError);
    expect(controller.errorMessage.value, startsWith('لم نعثر على الحاسوب'));
    expect(controller.needsPairing.value, isFalse);
    serve([laptopFile('p1')]);
    await controller.load();
    expect(controller.state.value, LoadingState.doneWithData);
    expect(repo.loads, 2);
  });

  test('a stranger laptop asks to pair again', () async {
    repo.next = const AppResponse.fail(AppFailure(FailureKind.notYourLaptop));
    final controller = LaptopFilesController();
    await controller.load();
    expect(controller.needsPairing.value, isTrue);
  });

  test('limited access shows the note', () async {
    serve([laptopFile('p1')], access: GalleryAccess.limited);
    final controller = LaptopFilesController();
    await controller.load();
    expect(controller.showsLimitedNote, isTrue);
  });

  test('thumbnails only for files still on the phone, asked once', () async {
    final controller = LaptopFilesController();
    final onPhone = laptopFile('p1');
    final gone = laptopFile('p2', status: LaptopFileStatus.laptopOnly);
    expect(controller.thumbnail(gone), isNull);
    final first = controller.thumbnail(onPhone);
    expect(identical(first, controller.thumbnail(onPhone)), isTrue);
    await first;
    expect(repo.thumbnailsAsked, ['p1']);
  });
}
