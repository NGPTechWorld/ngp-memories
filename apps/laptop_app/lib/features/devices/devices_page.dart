import 'package:flutter/material.dart';
import 'package:get/get.dart';

import 'package:laptop_app/core/themes/memories_tokens.dart';
import 'package:laptop_app/core/utils/formatters.dart';
import 'package:laptop_app/core/utils/string_manager.dart';
import 'package:laptop_app/data/entity/device_summary.dart';
import 'package:laptop_app/data/enums/loading_state_enum.dart';
import 'package:laptop_app/features/devices/devices_controller.dart';
import 'package:laptop_app/features/widgets/state_views.dart';

class DevicesPage extends GetView<DevicesController> {
  const DevicesPage({super.key});

  @override
  Widget build(BuildContext context) {
    final tokens = context.tokens;
    return MessageListener(
      message: controller.message,
      child: SingleChildScrollView(
        padding: EdgeInsetsDirectional.all(tokens.pageDesktop),
        child: Align(
          alignment: AlignmentDirectional.topStart,
          child: ConstrainedBox(
            constraints: BoxConstraints(maxWidth: tokens.contentMaxWidth),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Text(
                  StringManager.devicesTitle.tr,
                  style: Theme.of(context).textTheme.headlineSmall,
                ),
                SizedBox(height: tokens.sectionGap),
                Obx(
                  () => switch (controller.state.value) {
                    LoadingState.idle ||
                    LoadingState.loading => const LoadingCard(),
                    LoadingState.hasError => ErrorCard(
                      message: StringManager.errorServerNotRunning.tr,
                      onRetry: controller.load,
                    ),
                    LoadingState.doneWithNoData => EmptyCard(
                      message: StringManager.devicesEmpty.tr,
                    ),
                    LoadingState.doneWithData => Column(
                      children: [
                        for (final device in controller.devices) ...[
                          _DeviceTile(device: device, controller: controller),
                          SizedBox(height: tokens.contentGap),
                        ],
                      ],
                    ),
                  },
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class _DeviceTile extends StatelessWidget {
  const _DeviceTile({required this.device, required this.controller});

  final DeviceSummary device;
  final DevicesController controller;

  Future<void> _confirmRemove(BuildContext context) async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: Text(
          StringManager.removeTitle.trParams({'device': device.deviceName}),
        ),
        content: Text(StringManager.removeBody.tr),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(context).pop(false),
            child: Text(StringManager.actionCancel.tr),
          ),
          FilledButton(
            style: FilledButton.styleFrom(
              backgroundColor: Theme.of(context).colorScheme.error,
              foregroundColor: Theme.of(context).colorScheme.onError,
            ),
            onPressed: () => Navigator.of(context).pop(true),
            child: Text(StringManager.actionRemove.tr),
          ),
        ],
      ),
    );
    if (confirmed ?? false) await controller.remove(device);
  }

  @override
  Widget build(BuildContext context) {
    final tokens = context.tokens;
    final theme = Theme.of(context);
    final platform = device.platform == 'ios'
        ? StringManager.platformIos.tr
        : StringManager.platformAndroid.tr;
    final lastSeen = device.lastSeenAt == null
        ? StringManager.lastSeenNever.tr
        : StringManager.lastSeen.trParams({
            'time': Formatters.moment(device.lastSeenAt!, controller.now),
          });
    final inventory = device.lastInventoryAt == null
        ? null
        : StringManager.lastInventory.trParams({
            'time': Formatters.moment(device.lastInventoryAt!, controller.now),
          });
    return Card(
      child: Padding(
        padding: EdgeInsetsDirectional.all(tokens.cardPadding),
        child: Row(
          children: [
            Icon(
              device.platform == 'ios'
                  ? Icons.phone_iphone_rounded
                  : Icons.phone_android_rounded,
            ),
            SizedBox(width: tokens.contentGap),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(device.deviceName, style: theme.textTheme.titleMedium),
                  Text(
                    [platform, lastSeen, ?inventory].join(' · '),
                    style: theme.textTheme.bodySmall?.copyWith(
                      color: theme.colorScheme.onSurfaceVariant,
                    ),
                  ),
                ],
              ),
            ),
            Obx(
              () => OutlinedButton.icon(
                onPressed: controller.removingId.value == null
                    ? () => _confirmRemove(context)
                    : null,
                icon: const Icon(Icons.link_off_rounded),
                label: Text(StringManager.actionRemove.tr),
              ),
            ),
          ],
        ),
      ),
    );
  }
}
