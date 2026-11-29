import 'dart:async';

import 'package:get/get.dart';
import 'package:memories_server/memories_server.dart';

import 'package:laptop_app/core/utils/clock.dart';
import 'package:laptop_app/core/utils/string_manager.dart';
import 'package:laptop_app/data/entity/device_summary.dart';
import 'package:laptop_app/data/entity/server_status.dart';
import 'package:laptop_app/data/enums/loading_state_enum.dart';
import 'package:laptop_app/data/repos/server_repository.dart';

/// Paired phones with their last activity; removing one revokes its token and keeps its files.
class DevicesController extends GetxController {
  final ServerRepository _server = Get.find<ServerRepository>();
  final Clock _clock = Get.find<Clock>();

  final Rx<LoadingState> state = LoadingState.idle.obs;
  final RxList<DeviceSummary> devices = <DeviceSummary>[].obs;
  final RxnString removingId = RxnString();

  /// A translated message for the page to show once (snack bar); cleared by the page.
  final RxnString message = RxnString();

  StreamSubscription<ServerEvent>? _events;
  StreamSubscription<ServerStatus?>? _statusChanges;

  DateTime get now => _clock.now();

  @override
  void onInit() {
    super.onInit();
    _events = _server.events.listen((_) => load());
    _statusChanges = _server.statusChanges.listen((_) => load());
    load();
  }

  void load() {
    final result = _server.devices();
    if (!result.success) {
      devices.clear();
      state.value = LoadingState.hasError;
      return;
    }
    devices.assignAll(result.data!);
    state.value = devices.isEmpty
        ? LoadingState.doneWithNoData
        : LoadingState.doneWithData;
  }

  Future<void> remove(DeviceSummary device) async {
    if (removingId.value != null) return;
    removingId.value = device.deviceId;
    final result = await _server.removeDevice(device.deviceId);
    removingId.value = null;
    message.value = result.success
        ? StringManager.removeDone.trParams({'device': device.deviceName})
        : result.getErrorMessage();
    load();
  }

  @override
  void onClose() {
    _events?.cancel();
    _statusChanges?.cancel();
    super.onClose();
  }
}
