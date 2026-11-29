import 'package:flutter/material.dart';
import 'package:get/get.dart';

import '/core/services/settings/album_filter.dart';
import '/core/themes/memories_tokens.dart';
import '/core/utils/string_manager.dart';
import '/data/enums/loading_state_enum.dart';
import '/features/albums/albums_controller.dart';
import '/features/widgets/notice_banner.dart';
import '/features/widgets/status_chip.dart';

class AlbumsPage extends GetView<AlbumsController> {
  const AlbumsPage({super.key});

  @override
  Widget build(BuildContext context) {
    final tokens = context.tokens;
    final text = Theme.of(context).textTheme;
    return Scaffold(
      appBar: AppBar(title: Text(StringManager.albumsTitle.tr)),
      body: SafeArea(
        child: Obx(
          () => ListView(
            padding: EdgeInsetsDirectional.all(tokens.pagePadding),
            children: [
              RadioGroup<AlbumFilterMode>(
                groupValue: controller.mode.value,
                onChanged: (mode) {
                  if (mode != null) controller.setMode(mode);
                },
                child: Card(
                  child: Column(
                    children: [
                      _ModeTile(
                        mode: AlbumFilterMode.all,
                        title: StringManager.albumModeAll.tr,
                      ),
                      _ModeTile(
                        mode: AlbumFilterMode.only,
                        title: StringManager.albumModeOnly.tr,
                      ),
                      _ModeTile(
                        mode: AlbumFilterMode.except,
                        title: StringManager.albumModeExcept.tr,
                      ),
                    ],
                  ),
                ),
              ),
              SizedBox(height: tokens.iconLabelGap),
              Text(StringManager.albumsNeverDeleted.tr, style: text.bodySmall),
              if (controller.showsAlbums) ...[
                SizedBox(height: tokens.sectionGap),
                Text(controller.pickLabel, style: text.titleMedium),
                SizedBox(height: tokens.iconLabelGap),
                ..._albums(context),
              ],
            ],
          ),
        ),
      ),
      bottomNavigationBar: SafeArea(
        child: Padding(
          padding: EdgeInsetsDirectional.all(tokens.pagePadding),
          child: Obx(
            () => Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                if (controller.needsSelection) ...[
                  Text(
                    StringManager.albumsChooseOne.tr,
                    textAlign: TextAlign.center,
                    style: text.bodySmall,
                  ),
                  SizedBox(height: tokens.iconLabelGap),
                ],
                FilledButton(
                  key: const ValueKey('albums-save'),
                  onPressed: controller.canSave ? controller.save : null,
                  child: Text(StringManager.albumsSave.tr),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  List<Widget> _albums(BuildContext context) =>
      switch (controller.state.value) {
        LoadingState.idle || LoadingState.loading => const [
          Center(child: CircularProgressIndicator()),
        ],
        LoadingState.hasError => [
          NoticeBanner(
            text: controller.errorMessage.value ?? '',
            tone: CardTone.failed,
            actionLabel: StringManager.retry.tr,
            onAction: controller.load,
          ),
        ],
        LoadingState.doneWithNoData => [
          NoticeBanner(
            text: StringManager.albumsEmpty.tr,
            tone: CardTone.pending,
            actionLabel: StringManager.retry.tr,
            onAction: controller.load,
          ),
        ],
        LoadingState.doneWithData => [
          Card(
            child: Column(
              children: [
                for (final album in controller.albums)
                  CheckboxListTile(
                    key: ValueKey('album-${album.name}'),
                    value: controller.selected.contains(album.name),
                    onChanged: (_) => controller.toggle(album.name),
                    title: Text(album.name),
                    subtitle: Text(controller.countLabel(album)),
                  ),
              ],
            ),
          ),
        ],
      };
}

class _ModeTile extends StatelessWidget {
  const _ModeTile({required this.mode, required this.title});

  final AlbumFilterMode mode;
  final String title;

  @override
  Widget build(BuildContext context) => RadioListTile<AlbumFilterMode>(
    key: ValueKey('album-mode-${mode.name}'),
    value: mode,
    title: Text(title),
  );
}
