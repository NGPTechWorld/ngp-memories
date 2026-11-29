import 'dart:async';

import 'package:get/get.dart';
import 'package:memories_server/memories_server.dart';

import 'package:laptop_app/core/utils/clock.dart';
import 'package:laptop_app/data/entity/device_summary.dart';
import 'package:laptop_app/data/entity/lan_address.dart';
import 'package:laptop_app/data/entity/pairing_code.dart';
import 'package:laptop_app/data/entity/server_status.dart';
import 'package:laptop_app/data/entity/transfer_progress.dart';
import 'package:laptop_app/data/enums/loading_state_enum.dart';
import 'package:laptop_app/data/repos/server_repository.dart';
import 'package:laptop_app/data/repos/settings_repository.dart';

/// Pairing QR, server status, per-device coverage and live transfer progress.
class HomeController extends GetxController {
  final ServerRepository _server = Get.find<ServerRepository>();
  final SettingsRepository _settings = Get.find<SettingsRepository>();
  final Clock _clock = Get.find<Clock>();

  final Rx<LoadingState> state = LoadingState.idle.obs;
  final Rxn<ServerStatus> status = Rxn<ServerStatus>();
  final RxList<DeviceSummary> devices = <DeviceSummary>[].obs;
  final RxMap<String, TransferProgress> progress =
      <String, TransferProgress>{}.obs;
  final RxList<LanAddress> addresses = <LanAddress>[].obs;
  final Rxn<LanAddress> selectedAddress = Rxn<LanAddress>();
  final Rxn<PairingCode> pairingCode = Rxn<PairingCode>();

  /// Ticks every second so the QR countdown and "copying" chips stay current.
  late final Rx<DateTime> now = _clock.now().obs;

  StreamSubscription<ServerEvent>? _events;
  StreamSubscription<ServerStatus?>? _statusChanges;
  Timer? _ticker;

  bool get isCodeExpired => pairingCode.value?.isExpiredAt(now.value) ?? true;

  Duration get codeRemaining =>
      pairingCode.value?.remainingAt(now.value) ?? Duration.zero;

  @override
  void onInit() {
    super.onInit();
    _events = _server.events.listen(_onEvent);
    _statusChanges = _server.statusChanges.listen((_) => load());
    _ticker = Timer.periodic(const Duration(seconds: 1), (_) => tick());
    load();
  }

  void tick() => now.value = _clock.now();

  Future<void> load() async {
    state.value = LoadingState.loading;
    status.value = _server.status;
    if (status.value == null) {
      pairingCode.value = null;
      devices.clear();
      state.value = LoadingState.hasError;
      return;
    }
    final found = (await _server.lanAddresses()).data ?? const [];
    addresses.assignAll(found);
    final previous = selectedAddress.value;
    selectedAddress.value = previous != null && found.contains(previous)
        ? previous
        : (found.isEmpty ? null : found.first);
    refreshCode();
    refreshDevices();
    state.value = LoadingState.doneWithData;
  }

  void selectAddress(LanAddress address) {
    if (address == selectedAddress.value) return;
    selectedAddress.value = address;
    refreshCode();
  }

  /// A new single-use code; the previous one stops working.
  void refreshCode() {
    final host = selectedAddress.value?.address;
    if (host == null) {
      pairingCode.value = null;
      return;
    }
    tick();
    pairingCode.value = _server.createPairingCode(host).data;
  }

  void refreshDevices() {
    final result = _server.devices();
    if (result.success) devices.assignAll(result.data!);
  }

  void _onEvent(ServerEvent event) {
    final at = _clock.now();
    now.value = at;
    if (event.type == ServerEventType.removed) {
      // Removed on the laptop: drop the card and its counters at once.
      progress.remove(event.deviceId);
      refreshDevices();
      return;
    }
    final current =
        progress[event.deviceId] ?? TransferProgress(deviceId: event.deviceId);
    progress[event.deviceId] = current.apply(event, at);
    refreshDevices();
    // The code was used: show a fresh one for the next phone.
    if (event.type == ServerEventType.paired) refreshCode();
  }

  TransferProgress? progressFor(String deviceId) => progress[deviceId];

  /// "Verified 8 of 25 in this batch": verified this session plus what is still on the phone.
  int batchTotal(DeviceSummary device) =>
      (progress[device.deviceId]?.verified ?? 0) +
      device.coverage.remainingTotal;

  /// Hides the "certificate replaced, pair again" banner for good.
  Future<void> dismissCertificateNotice() async {
    await _server.dismissCertificateNotice();
    status.value = _server.status;
  }

  Future<void> openLibrary() async {
    final path = status.value?.libraryPath;
    if (path != null) await _settings.openFolder(path);
  }

  @override
  void onClose() {
    _ticker?.cancel();
    _events?.cancel();
    _statusChanges?.cancel();
    super.onClose();
  }
}
