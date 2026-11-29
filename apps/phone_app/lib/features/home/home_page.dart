import 'package:flutter/material.dart';
import 'package:get/get.dart';

import '/core/themes/design_tokens.dart';
import '/core/themes/memories_tokens.dart';
import '/core/utils/string_manager.dart';
import '/data/enums/loading_state_enum.dart';
import '/features/home/home_controller.dart';
import '/features/home/widgets/coverage_card.dart';
import '/features/widgets/loading_card.dart';
import '/features/widgets/notice_banner.dart';
import '/features/widgets/status_chip.dart';

class HomePage extends GetView<HomeController> {
  const HomePage({super.key});

  @override
  Widget build(BuildContext context) {
    final tokens = context.tokens;
    return Scaffold(
      appBar: AppBar(
        title: Text(StringManager.appName.tr),
        actions: [
          IconButton(
            key: const ValueKey('open-restore'),
            tooltip: StringManager.restore.tr,
            onPressed: controller.openRestore,
            icon: const Icon(Icons.settings_backup_restore_rounded),
          ),
          IconButton(
            key: const ValueKey('open-settings'),
            tooltip: StringManager.settings.tr,
            onPressed: controller.openSettings,
            icon: const Icon(Icons.settings_outlined),
          ),
        ],
      ),
      body: SafeArea(
        child: Obx(() {
          if (controller.state.value == LoadingState.loading ||
              controller.state.value == LoadingState.idle) {
            return const LoadingCard();
          }
          final problem = controller.pairingProblem.value;
          final notice = controller.notice.value;
          return RefreshIndicator(
            onRefresh: () async {
              await controller.refreshStatus();
              await controller.checkLaptop();
            },
            child: ListView(
              padding: EdgeInsetsDirectional.all(tokens.pagePadding),
              children: [
                CoverageCard(
                  model: controller.card,
                  languageCode: controller.languageCode,
                  onAllowAllPhotos: controller.openPermissionGuide,
                ),
                SizedBox(height: tokens.contentGap),
                Card(
                  child: ListTile(
                    key: const ValueKey('home-albums'),
                    leading: const Icon(Icons.photo_album_outlined),
                    title: Text(StringManager.settingsAlbums.tr),
                    subtitle: Text(controller.albumsSummary),
                    trailing: const Icon(Icons.chevron_right_rounded),
                    onTap: controller.openAlbums,
                  ),
                ),
                SizedBox(height: tokens.sectionGap),
                if (problem != null) ...[
                  NoticeBanner(
                    key: const ValueKey('pairing-problem'),
                    text: problem,
                    tone: CardTone.failed,
                    actionLabel: StringManager.pairAgain.tr,
                    onAction: controller.pairAgain,
                  ),
                  SizedBox(height: tokens.contentGap),
                ],
                _LaptopStatus(controller: controller),
                SizedBox(height: tokens.contentGap),
                if (controller.interruptedText != null) ...[
                  _InterruptedRun(controller: controller),
                  SizedBox(height: tokens.contentGap),
                ],
                if (controller.isRunning.value)
                  _Progress(controller: controller)
                else if (controller.otherRunText != null)
                  NoticeBanner(
                    key: const ValueKey('other-run'),
                    text: controller.otherRunText!,
                    tone: CardTone.copying,
                    actionLabel: controller.canStopOtherRun
                        ? StringManager.stopOtherRun.tr
                        : null,
                    onAction: controller.canStopOtherRun
                        ? controller.requestStop
                        : null,
                  )
                else
                  FilledButton.icon(
                    key: const ValueKey('start-backup'),
                    onPressed: problem == null ? controller.startBackup : null,
                    icon: const Icon(Icons.upload_rounded),
                    label: Text(StringManager.startBackup.tr),
                  ),
                SizedBox(height: tokens.iconLabelGap),
                OutlinedButton.icon(
                  key: const ValueKey('open-laptop-files'),
                  onPressed: controller.openLaptopFiles,
                  icon: const Icon(Icons.photo_library_outlined),
                  label: Text(StringManager.openLaptopFiles.tr),
                ),
                if (notice != null) ...[
                  SizedBox(height: tokens.contentGap),
                  NoticeBanner(
                    key: const ValueKey('home-notice'),
                    text: notice.text,
                    tone: notice.tone,
                    actionLabel: notice.opensSettings
                        ? StringManager.howToAllow.tr
                        : null,
                    onAction: notice.opensSettings
                        ? controller.openPermissionGuide
                        : null,
                  ),
                ],
              ],
            ),
          );
        }),
      ),
    );
  }
}

class _LaptopStatus extends StatelessWidget {
  const _LaptopStatus({required this.controller});

  final HomeController controller;

  @override
  Widget build(BuildContext context) {
    final tokens = context.tokens;
    final name = controller.laptopName;
    final (text, tone) = switch (controller.laptopState.value) {
      LaptopState.checking => (
        StringManager.laptopChecking.trParams({'name': name}),
        CardTone.copying,
      ),
      LaptopState.online => (
        StringManager.laptopOnline.trParams({'name': name}),
        CardTone.verified,
      ),
      LaptopState.notFound => (
        StringManager.laptopNotFound.tr,
        CardTone.pending,
      ),
    };
    final pair = pairFor(tokens, tone);
    return Card(
      child: Padding(
        padding: EdgeInsetsDirectional.all(tokens.contentGap),
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Icon(
              Icons.laptop_rounded,
              size: tokens.iconRegular,
              color: pair.onSurface,
            ),
            SizedBox(width: tokens.iconLabelGap),
            Expanded(
              child: Text(
                text,
                key: const ValueKey('laptop-status'),
                style: Theme.of(context).textTheme.bodyLarge,
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _Progress extends StatelessWidget {
  const _Progress({required this.controller});

  final HomeController controller;

  @override
  Widget build(BuildContext context) {
    final tokens = context.tokens;
    final progress = controller.progress.value;
    final total = progress?.filesTotal ?? 0;
    final value = total == 0 ? null : progress!.filesDone / total;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        ClipRRect(
          borderRadius: BorderRadius.circular(tokens.radiusStatusChip),
          child: LinearProgressIndicator(
            key: const ValueKey('backup-progress'),
            value: value,
            minHeight: DesignTokens.spacingScale[1],
            color: tokens.copying.onSurface,
            backgroundColor: tokens.copying.surface,
          ),
        ),
        SizedBox(height: tokens.contentGap),
        OutlinedButton.icon(
          key: const ValueKey('stop-backup'),
          onPressed: controller.requestStop,
          icon: const Icon(Icons.stop_rounded),
          label: Text(StringManager.stopBackup.tr),
        ),
      ],
    );
  }
}

/// «النسخ السابق وقف لما تسكّر التطبيق. انحفظ X من Y ملف.» with «كمّل» and «بعدين».
class _InterruptedRun extends StatelessWidget {
  const _InterruptedRun({required this.controller});

  final HomeController controller;

  @override
  Widget build(BuildContext context) {
    final tokens = context.tokens;
    final pair = pairFor(tokens, CardTone.pending);
    return Card(
      key: const ValueKey('interrupted-run'),
      color: pair.surface,
      child: Padding(
        padding: EdgeInsetsDirectional.all(tokens.contentGap),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Text(
              controller.interruptedText!,
              style: Theme.of(
                context,
              ).textTheme.bodyLarge?.copyWith(color: pair.onSurface),
            ),
            SizedBox(height: tokens.contentGap),
            Row(
              mainAxisAlignment: MainAxisAlignment.end,
              children: [
                TextButton(
                  key: const ValueKey('interrupted-later'),
                  onPressed: controller.dismissInterrupted,
                  child: Text(StringManager.interruptedLater.tr),
                ),
                SizedBox(width: tokens.iconLabelGap),
                FilledButton.icon(
                  key: const ValueKey('interrupted-continue'),
                  onPressed: controller.continueInterrupted,
                  icon: const Icon(Icons.play_arrow_rounded),
                  label: Text(StringManager.interruptedContinue.tr),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }
}
