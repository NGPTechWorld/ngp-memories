import 'package:flutter/material.dart';
import 'package:get/get.dart';

import '/core/themes/design_tokens.dart';
import '/core/themes/memories_tokens.dart';
import '/core/utils/string_manager.dart';
import '/data/enums/loading_state_enum.dart';
import '/features/restore/restore_controller.dart';
import '/features/widgets/loading_card.dart';
import '/features/widgets/notice_banner.dart';
import '/features/widgets/status_chip.dart';

class RestorePage extends GetView<RestoreController> {
  const RestorePage({super.key});

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: Text(StringManager.restoreTitle.tr)),
      body: SafeArea(
        child: Obx(
          () => switch (controller.phase.value) {
            RestorePhase.choosing => _Choosing(controller: controller),
            RestorePhase.running => _Running(controller: controller),
            RestorePhase.finished => _Finished(controller: controller),
          },
        ),
      ),
    );
  }
}

class _Choosing extends StatelessWidget {
  const _Choosing({required this.controller});

  final RestoreController controller;

  @override
  Widget build(BuildContext context) {
    final tokens = context.tokens;
    final text = Theme.of(context).textTheme;
    switch (controller.state.value) {
      case LoadingState.idle || LoadingState.loading:
        return LoadingCard(message: StringManager.statusConnecting.tr);
      case LoadingState.hasError:
        return ListView(
          padding: EdgeInsetsDirectional.all(tokens.pagePadding),
          children: [
            NoticeBanner(
              text: controller.errorMessage.value ?? '',
              tone: CardTone.failed,
              actionLabel: controller.needsPairing.value
                  ? StringManager.pairAgain.tr
                  : StringManager.retry.tr,
              onAction: controller.needsPairing.value
                  ? controller.pairAgain
                  : controller.loadSources,
            ),
          ],
        );
      case LoadingState.doneWithNoData:
        return ListView(
          padding: EdgeInsetsDirectional.all(tokens.pagePadding),
          children: [
            NoticeBanner(
              text: StringManager.restoreEmpty.tr,
              tone: CardTone.pending,
            ),
            SizedBox(height: tokens.contentGap),
            OutlinedButton(
              onPressed: controller.finish,
              child: Text(StringManager.done.tr),
            ),
          ],
        );
      case LoadingState.doneWithData:
        final selected = controller.selected.value;
        return ListView(
          padding: EdgeInsetsDirectional.all(tokens.pagePadding),
          children: [
            Text(StringManager.restorePickSource.tr, style: text.titleMedium),
            SizedBox(height: tokens.contentGap),
            RadioGroup<String>(
              groupValue: selected?.device.deviceId,
              onChanged: (id) => controller.select(
                controller.sources.firstWhere((s) => s.device.deviceId == id),
              ),
              child: Column(
                children: [
                  for (final source in controller.sources)
                    Padding(
                      padding: EdgeInsetsDirectional.only(
                        bottom: DesignTokens.spacingScale[1],
                      ),
                      child: Card(
                        child: RadioListTile<String>(
                          value: source.device.deviceId,
                          title: Text(source.device.deviceName),
                          subtitle: Text(controller.countsOf(source)),
                        ),
                      ),
                    ),
                ],
              ),
            ),
            SizedBox(height: tokens.contentGap),
            FilledButton.icon(
              key: const ValueKey('start-restore'),
              onPressed: selected == null ? null : controller.startRestore,
              icon: const Icon(Icons.download_rounded),
              label: Text(StringManager.restoreStart.tr),
            ),
          ],
        );
    }
  }
}

class _Running extends StatelessWidget {
  const _Running({required this.controller});

  final RestoreController controller;

  @override
  Widget build(BuildContext context) {
    final tokens = context.tokens;
    final progress = controller.progress.value;
    final total = progress?.filesTotal ?? 0;
    return ListView(
      padding: EdgeInsetsDirectional.all(tokens.pagePadding),
      children: [
        Text(
          controller.progressText,
          key: const ValueKey('restore-progress-text'),
          style: Theme.of(context).textTheme.titleMedium,
        ),
        SizedBox(height: tokens.contentGap),
        ClipRRect(
          borderRadius: BorderRadius.circular(tokens.radiusStatusChip),
          child: LinearProgressIndicator(
            value: total == 0 ? null : progress!.filesDone / total,
            minHeight: DesignTokens.spacingScale[1],
            color: tokens.copying.onSurface,
            backgroundColor: tokens.copying.surface,
          ),
        ),
        SizedBox(height: tokens.sectionGap),
        OutlinedButton.icon(
          onPressed: controller.requestStop,
          icon: const Icon(Icons.stop_rounded),
          label: Text(StringManager.stopRestore.tr),
        ),
      ],
    );
  }
}

class _Finished extends StatelessWidget {
  const _Finished({required this.controller});

  final RestoreController controller;

  @override
  Widget build(BuildContext context) {
    final tokens = context.tokens;
    return ListView(
      padding: EdgeInsetsDirectional.all(tokens.pagePadding),
      children: [
        NoticeBanner(
          key: const ValueKey('restore-result'),
          text: controller.resultMessage.value ?? '',
          tone: controller.resultTone.value,
          actionLabel: controller.needsPairing.value
              ? StringManager.pairAgain.tr
              : null,
          onAction: controller.needsPairing.value ? controller.pairAgain : null,
        ),
        if (controller.resultNote.value != null) ...[
          SizedBox(height: tokens.contentGap),
          Text(
            controller.resultNote.value!,
            key: const ValueKey('restore-note'),
            style: Theme.of(context).textTheme.bodySmall,
          ),
        ],
        SizedBox(height: tokens.contentGap),
        FilledButton(
          key: const ValueKey('restore-finish'),
          onPressed: controller.finish,
          child: Text(StringManager.done.tr),
        ),
      ],
    );
  }
}
