import 'dart:async';
import 'dart:io';
import 'dart:ui';

import 'package:get/get.dart';
import 'package:laptop_app/core/routes/app_navigator.dart';
import 'package:laptop_app/core/services/desktop/startup_service.dart';
import 'package:laptop_app/core/services/settings/language_service.dart';
import 'package:laptop_app/core/utils/clock.dart';
import 'package:laptop_app/data/entity/device_summary.dart';
import 'package:laptop_app/data/entity/gallery_item.dart';
import 'package:laptop_app/data/entity/lan_address.dart';
import 'package:laptop_app/data/entity/laptop_settings.dart';
import 'package:laptop_app/data/entity/pairing_code.dart';
import 'package:laptop_app/data/entity/server_status.dart';
import 'package:laptop_app/data/enums/legal_document.dart';
import 'package:laptop_app/data/models/app_failure.dart';
import 'package:laptop_app/data/models/app_response.dart';
import 'package:laptop_app/data/repos/gallery_repository.dart';
import 'package:laptop_app/data/repos/legal_repository.dart';
import 'package:laptop_app/data/repos/server_repository.dart';
import 'package:laptop_app/data/repos/settings_repository.dart';
import 'package:memories_core/memories_core.dart';
import 'package:memories_server/memories_server.dart';

const testSettings = LaptopSettings(
  libraryPath: 'D:/Pictures/NGP Memories',
  laptopName: 'MO-LAPTOP',
  port: 47321,
  languageCode: 'ar',
);

class FakeClock extends Clock {
  FakeClock(this.value);

  DateTime value;

  @override
  DateTime now() => value;
}

class FakeNavigator extends AppNavigator {
  final List<(String, Object?)> visits = [];

  @override
  Future<void> offAll(String route, {Object? arguments}) async =>
      visits.add((route, arguments));

  @override
  Future<void> to(String route, {Object? arguments}) async =>
      visits.add((route, arguments));
}

class FakeLegalRepository implements LegalRepository {
  final Map<(LegalDocument, String), String> texts = {};
  final List<(LegalDocument, String)> requests = [];

  @override
  Future<AppResponse<String>> load(
    LegalDocument document,
    String languageCode,
  ) async {
    requests.add((document, languageCode));
    return AppResponse.ok(
      texts[(document, languageCode)] ?? '# ${document.name} $languageCode',
    );
  }
}

class FakeSettingsRepository implements SettingsRepository {
  AppResponse<LaptopSettings?> loadResult = AppResponse.ok(testSettings);

  /// Makes [load] slower than the first frame, like reading the real file.
  Duration? loadDelay;
  bool failSave = false;
  final List<LaptopSettings> saved = [];
  final List<String> opened = [];
  String? picked;

  @override
  Future<AppResponse<LaptopSettings?>> load() async {
    if (loadDelay != null) await Future<void>.delayed(loadDelay!);
    return loadResult;
  }

  @override
  Future<AppResponse<LaptopSettings>> save(LaptopSettings settings) async {
    if (failSave) {
      return AppResponse.fail(
        const AppFailure(FailureCode.settingsUnavailable),
      );
    }
    saved.add(settings);
    loadResult = AppResponse.ok(settings);
    return AppResponse.ok(settings);
  }

  @override
  LaptopSettings defaults() => testSettings;

  @override
  Future<AppResponse<String?>> pickFolder({String? initialPath}) async =>
      AppResponse.ok(picked);

  @override
  Future<AppResponse<bool>> openFolder(String path) async {
    opened.add(path);
    return AppResponse.ok(true);
  }
}

class FakeServerRepository implements ServerRepository {
  final StreamController<ServerEvent> eventsController =
      StreamController.broadcast();
  final StreamController<ServerStatus?> statusController =
      StreamController.broadcast();

  /// Failure returned by [start] for a given library path.
  final Map<String, AppFailure> startFailures = {};
  final List<LaptopSettings> starts = [];
  List<LanAddress> lan = const [
    LanAddress(interfaceName: 'Wi-Fi', address: '192.168.1.20'),
    LanAddress(interfaceName: 'Ethernet', address: '10.0.0.5'),
  ];
  List<DeviceSummary> deviceList = [];
  final List<String> codesFor = [];
  final List<String> removed = [];
  ServerStatus? _status;
  DateTime codeExpiry = DateTime.utc(2026, 11, 28, 12, 10);

  @override
  ServerStatus? get status => _status;

  set status(ServerStatus? value) => _status = value;

  @override
  Stream<ServerEvent> get events => eventsController.stream;

  @override
  Stream<ServerStatus?> get statusChanges => statusController.stream;

  @override
  Future<AppResponse<ServerStatus>> start(LaptopSettings settings) async {
    starts.add(settings);
    final failure = startFailures[settings.libraryPath];
    if (failure != null) {
      _status = null;
      return AppResponse.fail(failure);
    }
    final status = statusFor(settings);
    _status = status;
    statusController.add(status);
    return AppResponse.ok(status);
  }

  static ServerStatus statusFor(LaptopSettings settings, {int? port}) =>
      ServerStatus(
        port: port ?? settings.port,
        requestedPort: settings.port,
        libraryPath: settings.libraryPath,
        laptopName: settings.laptopName,
        certificateSha256: 'c' * 64,
        isAdvertising: true,
      );

  @override
  Future<AppResponse<bool>> stop() async {
    _status = null;
    return AppResponse.ok(true);
  }

  @override
  AppResponse<PairingCode> createPairingCode(String host) {
    if (_status == null) {
      return AppResponse.fail(const AppFailure(FailureCode.serverNotRunning));
    }
    codesFor.add(host);
    return AppResponse.ok(
      PairingCode(
        payload: 'ngpmemories:code${codesFor.length}',
        host: host,
        expiresAt: codeExpiry,
      ),
    );
  }

  @override
  Future<AppResponse<List<LanAddress>>> lanAddresses() async =>
      AppResponse.ok(lan);

  @override
  AppResponse<List<DeviceSummary>> devices() => _status == null
      ? AppResponse.fail(const AppFailure(FailureCode.serverNotRunning))
      : AppResponse.ok(
          deviceList.where((d) => !removed.contains(d.deviceId)).toList(),
        );

  @override
  Future<AppResponse<bool>> removeDevice(String deviceId) async {
    removed.add(deviceId);
    return AppResponse.ok(true);
  }

  int noticeDismissals = 0;

  @override
  Future<AppResponse<bool>> dismissCertificateNotice() async {
    noticeDismissals++;
    _status = _status?.withoutCertificateNotice();
    return AppResponse.ok(true);
  }

  @override
  String indexFolderOf(String libraryPath) => '$libraryPath/.ngp/index';

  LibrarySnapshot snapshot = const LibrarySnapshot(
    libraryPath: 'lib',
    owners: [],
  );

  @override
  AppResponse<LibrarySnapshot> librarySnapshot() => _status == null
      ? AppResponse.fail(const AppFailure(FailureCode.serverNotRunning))
      : AppResponse.ok(snapshot);
}

class FakeGalleryRepository implements GalleryRepository {
  List<GalleryDevice> library = [];
  AppFailure? failure;
  bool actionsSucceed = true;
  int loads = 0;
  final List<String> opened = [];
  final List<String> revealed = [];

  @override
  Future<AppResponse<List<GalleryDevice>>> load() async {
    loads++;
    final failure = this.failure;
    return failure == null
        ? AppResponse.ok(library)
        : AppResponse.fail(failure);
  }

  @override
  Future<AppResponse<bool>> openInDefaultApp(GalleryItem item) async {
    opened.add(item.absolutePath);
    return actionsSucceed
        ? AppResponse.ok(true)
        : AppResponse.fail(const AppFailure(FailureCode.openFileFailed));
  }

  @override
  Future<AppResponse<bool>> showInFolder(GalleryItem item) async {
    revealed.add(item.absolutePath);
    return actionsSucceed
        ? AppResponse.ok(true)
        : AppResponse.fail(const AppFailure(FailureCode.openFileFailed));
  }
}

GalleryItem galleryItem(
  String name, {
  String deviceId = 'd1',
  MediaType type = MediaType.photo,
  DateTime? takenAt,
  List<String> albums = const [],
}) => GalleryItem(
  deviceId: deviceId,
  sha256: name.padRight(64, '0'),
  relativePath: 'Galaxy/2026/11/$name',
  absolutePath: '/library/Galaxy/2026/11/$name',
  fileName: name,
  type: type,
  takenAt: takenAt ?? DateTime.utc(2026, 11, 20, 10),
  size: 2048,
  albums: albums,
);

/// Registers the fakes the way `AppBinding` registers the real ones.
Fakes registerFakes({DateTime? now}) {
  Get.testMode = true;
  final server = FakeServerRepository();
  final settings = FakeSettingsRepository();
  final navigator = FakeNavigator();
  final clock = FakeClock(now ?? DateTime.utc(2026, 11, 28, 12));
  final locales = <Locale>[];
  final language = LanguageService(
    updateLocale: (locale) async => locales.add(locale),
  );
  final gallery = FakeGalleryRepository();
  final startup = FakeStartupRegistry();
  Get.put<ServerRepository>(server);
  Get.put<GalleryRepository>(gallery);
  Get.put<SettingsRepository>(settings);
  Get.put<AppNavigator>(navigator);
  Get.put<Clock>(clock);
  Get.put<LanguageService>(language);
  Get.put<StartupService>(
    StartupService(
      registry: startup,
      marker: File(
        '${Directory.systemTemp.createTempSync('ngp_startup').path}/marker',
      ),
      executable: 'C:/Apps/laptop_app.exe',
      isSupported: true,
      isPackaged: false,
    ),
  );
  return Fakes(
    server,
    settings,
    navigator,
    clock,
    language,
    locales,
    gallery,
    startup,
  );
}

class Fakes {
  Fakes(
    this.server,
    this.settings,
    this.navigator,
    this.clock,
    this.language,
    this.locales,
    this.gallery,
    this.startup,
  );

  final FakeServerRepository server;
  final FakeSettingsRepository settings;
  final FakeNavigator navigator;
  final FakeClock clock;
  final LanguageService language;
  final List<Locale> locales;
  final FakeGalleryRepository gallery;
  final FakeStartupRegistry startup;
}

/// The Windows `Run` value in memory.
class FakeStartupRegistry implements StartupRegistry {
  String? command;
  bool failWrites = false;

  @override
  Future<String?> read() async => command;

  @override
  Future<void> write(String value) async {
    if (failWrites) throw const FileSystemException('denied');
    command = value;
  }

  @override
  Future<void> delete() async {
    if (failWrites) throw const FileSystemException('denied');
    command = null;
  }
}
