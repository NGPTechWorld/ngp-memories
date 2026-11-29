import 'package:flutter/material.dart';
import 'package:get/get.dart';

import 'package:laptop_app/core/themes/memories_tokens.dart';
import 'package:laptop_app/core/utils/formatters.dart';
import 'package:laptop_app/core/utils/string_manager.dart';
import 'package:laptop_app/features/home/home_controller.dart';
import 'package:laptop_app/features/widgets/state_views.dart';
import 'package:laptop_app/features/widgets/status_chip.dart';

/// Running state, port, library path and "open folder".
class ServerStatusCard extends StatelessWidget {
  const ServerStatusCard({super.key, required this.controller});

  final HomeController controller;

  @override
  Widget build(BuildContext context) {
    final tokens = context.tokens;
    final theme = Theme.of(context);
    final muted = theme.textTheme.bodySmall?.copyWith(
      color: theme.colorScheme.onSurfaceVariant,
    );
    return SectionCard(
      title: StringManager.statusTitle.tr,
      child: Obx(() {
        final status = controller.status.value;
        if (status == null) {
          return StatusChip(
            kind: StatusKind.error,
            label: StringManager.statusStopped.tr,
          );
        }
        return Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            StatusChip(
              kind: StatusKind.verified,
              label: StringManager.statusRunning.tr,
            ),
            SizedBox(height: tokens.contentGap),
            Text(status.laptopName, style: theme.textTheme.titleMedium),
            SizedBox(height: tokens.spacingXs),
            Text(
              StringManager.statusPort.trParams({
                'port': Formatters.count(status.port),
              }),
              style: theme.textTheme.bodyLarge,
            ),
            if (status.portFellBack) ...[
              SizedBox(height: tokens.iconLabelGap),
              StatusBanner(
                kind: StatusKind.pending,
                message: StringManager.statusPortFellBack.trParams({
                  'requested': Formatters.count(status.requestedPort),
                  'port': Formatters.count(status.port),
                }),
              ),
            ],
            if (!status.isAdvertising) ...[
              SizedBox(height: tokens.iconLabelGap),
              StatusBanner(
                kind: StatusKind.pending,
                message: StringManager.statusNotAdvertising.tr,
              ),
            ],
            SizedBox(height: tokens.contentGap),
            Text(StringManager.statusLibrary.tr, style: muted),
            SelectableText(
              status.libraryPath,
              style: theme.textTheme.bodyLarge,
            ),
            SizedBox(height: tokens.contentGap),
            OutlinedButton.icon(
              onPressed: controller.openLibrary,
              icon: const Icon(Icons.folder_open_rounded),
              label: Text(StringManager.actionOpenFolder.tr),
            ),
          ],
        );
      }),
    );
  }
}
