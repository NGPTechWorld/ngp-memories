import 'dart:io';

import 'package:flutter/material.dart';
import 'package:get/get.dart';

import 'package:laptop_app/core/themes/memories_tokens.dart';
import 'package:laptop_app/core/utils/formatters.dart';
import 'package:laptop_app/core/utils/string_manager.dart';
import 'package:laptop_app/data/entity/gallery_item.dart';
import 'package:laptop_app/data/enums/gallery_enums.dart';
import 'package:laptop_app/data/enums/loading_state_enum.dart';
import 'package:laptop_app/features/gallery/gallery_controller.dart';
import 'package:laptop_app/features/gallery/gallery_viewer_page.dart';
import 'package:laptop_app/features/widgets/state_views.dart';

/// Sizes of the gallery grid, derived from the touch target so they follow the tokens.
abstract final class GalleryLayout {
  /// Widest a grid tile gets; the grid fits as many columns as it can.
  static double thumbExtent(MemoriesTokens tokens) => tokens.targetMinSize * 4;

  /// The small cover next to a group name.
  static double coverSize(MemoriesTokens tokens) => tokens.targetMinSize;
}

/// «الملفات»: the library's verified files, phone → album or month → grid → viewer.
class GalleryPage extends GetView<GalleryController> {
  const GalleryPage({super.key});

  @override
  Widget build(BuildContext context) {
    final tokens = context.tokens;
    return MessageListener(
      message: controller.message,
      child: Padding(
        padding: EdgeInsetsDirectional.all(tokens.pageDesktop),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            _Header(controller: controller),
            SizedBox(height: tokens.sectionGap),
            Expanded(
              child: Obx(
                () => switch (controller.state.value) {
                  LoadingState.idle ||
                  LoadingState.loading => const LoadingCard(),
                  LoadingState.hasError => Align(
                    alignment: AlignmentDirectional.topStart,
                    child: ErrorCard(
                      message:
                          (controller.errorMessage.value ??
                                  StringManager.errorGeneric)
                              .tr,
                      onRetry: controller.load,
                    ),
                  ),
                  LoadingState.doneWithNoData => Align(
                    alignment: AlignmentDirectional.topStart,
                    child: EmptyCard(
                      message: StringManager.galleryEmpty.tr,
                      icon: Icons.photo_library_outlined,
                    ),
                  ),
                  LoadingState.doneWithData =>
                    controller.deviceId.value == null
                        ? _DeviceList(controller: controller)
                        : controller.groupKey.value == null
                        ? _GroupList(controller: controller)
                        : _Grid(controller: controller),
                },
              ),
            ),
          ],
        ),
      ),
    );
  }
}

String _groupLabel(GalleryGroup group) => switch (group.kind) {
  GalleryGroupKind.all => StringManager.galleryAllFiles.tr,
  GalleryGroupKind.noAlbum => StringManager.galleryNoAlbum.tr,
  GalleryGroupKind.album => group.album!,
  GalleryGroupKind.month => Formatters.monthYear(group.year!, group.month!),
};

String _countLabel(int count) =>
    StringManager.galleryCount.trParams({'count': Formatters.count(count)});

class _Header extends StatelessWidget {
  const _Header({required this.controller});

  final GalleryController controller;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final tokens = context.tokens;
    return Obx(() {
      final device = controller.device;
      final group = controller.group;
      final crumbs = [
        StringManager.galleryTitle.tr,
        if (device != null) device.deviceName,
        if (group != null) _groupLabel(group),
      ];
      return Row(
        children: [
          if (device != null) ...[
            IconButton(
              onPressed: controller.back,
              tooltip: StringManager.actionBack.tr,
              // Points to the start side, so it mirrors itself in RTL.
              icon: const BackButtonIcon(),
            ),
            SizedBox(width: tokens.iconLabelGap),
          ],
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  crumbs.join('  ›  '),
                  style: theme.textTheme.headlineSmall,
                  overflow: TextOverflow.ellipsis,
                ),
                if (device == null)
                  Text(
                    StringManager.galleryBody.tr,
                    style: theme.textTheme.bodyMedium?.copyWith(
                      color: theme.colorScheme.onSurfaceVariant,
                    ),
                  ),
              ],
            ),
          ),
          IconButton(
            onPressed: controller.load,
            tooltip: StringManager.actionRefresh.tr,
            icon: const Icon(Icons.refresh_rounded),
          ),
        ],
      );
    });
  }
}

class _DeviceList extends StatelessWidget {
  const _DeviceList({required this.controller});

  final GalleryController controller;

  @override
  Widget build(BuildContext context) {
    return Obx(() {
      final tokens = context.tokens;
      final theme = Theme.of(context);
      final devices = controller.devices;
      return ListView.separated(
        itemCount: devices.length + 1,
        separatorBuilder: (_, _) => SizedBox(height: tokens.contentGap),
        itemBuilder: (context, index) {
          if (index == 0) {
            return Text(
              StringManager.galleryChooseDevice.tr,
              style: theme.textTheme.titleMedium,
            );
          }
          final device = devices[index - 1];
          return Card(
            child: ListTile(
              contentPadding: EdgeInsetsDirectional.symmetric(
                horizontal: tokens.cardPadding,
                vertical: tokens.spacingXs,
              ),
              leading: Icon(
                device.platform == 'ios'
                    ? Icons.phone_iphone_rounded
                    : Icons.phone_android_rounded,
              ),
              title: Text(
                device.isRemoved
                    ? '${device.deviceName} '
                          '${StringManager.galleryRemovedDevice.tr}'
                    : device.deviceName,
              ),
              subtitle: Text(_countLabel(device.items.length)),
              trailing: const Icon(Icons.chevron_right_rounded),
              onTap: () => controller.openDevice(device.deviceId),
            ),
          );
        },
      );
    });
  }
}

class _GroupList extends StatelessWidget {
  const _GroupList({required this.controller});

  final GalleryController controller;

  @override
  Widget build(BuildContext context) {
    return Obx(() {
      final tokens = context.tokens;
      final groups = controller.groups;
      return Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          SegmentedButton<GalleryGrouping>(
            segments: [
              ButtonSegment(
                value: GalleryGrouping.month,
                icon: const Icon(Icons.calendar_month_outlined),
                label: Text(StringManager.galleryByMonth.tr),
              ),
              ButtonSegment(
                value: GalleryGrouping.album,
                icon: const Icon(Icons.photo_album_outlined),
                label: Text(StringManager.galleryByAlbum.tr),
              ),
            ],
            selected: {controller.grouping.value},
            onSelectionChanged: (value) => controller.setGrouping(value.single),
          ),
          SizedBox(height: tokens.contentGap),
          Expanded(
            child: ListView.separated(
              itemCount: groups.length,
              separatorBuilder: (_, _) => SizedBox(height: tokens.iconLabelGap),
              itemBuilder: (context, index) {
                final group = groups[index];
                return Card(
                  child: ListTile(
                    contentPadding: EdgeInsetsDirectional.symmetric(
                      horizontal: tokens.cardPadding,
                      vertical: tokens.spacingXs,
                    ),
                    leading: _Cover(items: group.items),
                    title: Text(_groupLabel(group)),
                    subtitle: Text(_countLabel(group.items.length)),
                    trailing: const Icon(Icons.chevron_right_rounded),
                    onTap: () => controller.openGroup(group.key),
                  ),
                );
              },
            ),
          ),
        ],
      );
    });
  }
}

/// The group's newest photo, small; an icon when it has only videos.
class _Cover extends StatelessWidget {
  const _Cover({required this.items});

  final List<GalleryItem> items;

  @override
  Widget build(BuildContext context) {
    final tokens = context.tokens;
    final size = GalleryLayout.coverSize(tokens);
    final photo = items.firstWhereOrNull((item) => !item.isVideo);
    return ClipRRect(
      borderRadius: BorderRadius.circular(tokens.radiusStatusChip),
      child: SizedBox.square(
        dimension: size,
        child: photo == null
            ? _VideoPlaceholder(iconSize: tokens.iconRegular)
            : _Thumbnail(item: photo, extent: size),
      ),
    );
  }
}

class _Grid extends StatelessWidget {
  const _Grid({required this.controller});

  final GalleryController controller;

  void _open(BuildContext context, List<GalleryItem> items, int index) {
    Navigator.of(context).push(
      MaterialPageRoute<void>(
        builder: (_) => GalleryViewerPage(
          items: items,
          initialIndex: index,
          controller: controller,
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return Obx(() {
      final tokens = context.tokens;
      final items = controller.items.toList();
      final extent = GalleryLayout.thumbExtent(tokens);
      return Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Wrap(
            spacing: tokens.contentGap,
            runSpacing: tokens.iconLabelGap,
            crossAxisAlignment: WrapCrossAlignment.center,
            children: [
              ConstrainedBox(
                constraints: BoxConstraints(maxWidth: extent * 2),
                child: _SearchField(controller: controller),
              ),
              SegmentedButton<GalleryFilter>(
                segments: [
                  ButtonSegment(
                    value: GalleryFilter.all,
                    label: Text(StringManager.galleryFilterAll.tr),
                  ),
                  ButtonSegment(
                    value: GalleryFilter.photos,
                    icon: const Icon(Icons.photo_outlined),
                    label: Text(StringManager.galleryFilterPhotos.tr),
                  ),
                  ButtonSegment(
                    value: GalleryFilter.videos,
                    icon: const Icon(Icons.videocam_outlined),
                    label: Text(StringManager.galleryFilterVideos.tr),
                  ),
                ],
                selected: {controller.filter.value},
                onSelectionChanged: (value) =>
                    controller.setFilter(value.single),
              ),
            ],
          ),
          SizedBox(height: tokens.contentGap),
          Expanded(
            child: items.isEmpty
                ? Align(
                    alignment: AlignmentDirectional.topStart,
                    child: EmptyCard(
                      message: StringManager.galleryNoResults.tr,
                      icon: Icons.search_off_rounded,
                    ),
                  )
                // Built lazily: only the visible tiles exist and decode.
                : GridView.builder(
                    gridDelegate: SliverGridDelegateWithMaxCrossAxisExtent(
                      maxCrossAxisExtent: extent,
                      mainAxisSpacing: tokens.iconLabelGap,
                      crossAxisSpacing: tokens.iconLabelGap,
                    ),
                    itemCount: items.length,
                    itemBuilder: (context, index) => _Tile(
                      item: items[index],
                      extent: extent,
                      onTap: () => _open(context, items, index),
                    ),
                  ),
          ),
        ],
      );
    });
  }
}

/// Keeps its own text controller so typing doesn't lose the cursor on rebuilds.
class _SearchField extends StatefulWidget {
  const _SearchField({required this.controller});

  final GalleryController controller;

  @override
  State<_SearchField> createState() => _SearchFieldState();
}

class _SearchFieldState extends State<_SearchField> {
  late final TextEditingController _text = TextEditingController(
    text: widget.controller.query.value,
  );

  @override
  void dispose() {
    _text.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => TextField(
    controller: _text,
    onChanged: widget.controller.setQuery,
    decoration: InputDecoration(
      prefixIcon: const Icon(Icons.search_rounded),
      hintText: StringManager.gallerySearchHint.tr,
      isDense: true,
    ),
  );
}

class _Tile extends StatelessWidget {
  const _Tile({required this.item, required this.extent, required this.onTap});

  final GalleryItem item;
  final double extent;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final tokens = context.tokens;
    return Tooltip(
      message: item.fileName,
      child: Semantics(
        button: true,
        label: item.fileName,
        child: ClipRRect(
          borderRadius: BorderRadius.circular(tokens.radiusButton),
          child: Material(
            child: InkWell(
              onTap: onTap,
              child: item.isVideo
                  ? _VideoPlaceholder(iconSize: tokens.iconRegular * 2)
                  : _Thumbnail(item: item, extent: extent),
            ),
          ),
        ),
      ),
    );
  }
}

/// A photo decoded at tile size (`cacheWidth`), so a large grid stays light on memory.
class _Thumbnail extends StatelessWidget {
  const _Thumbnail({required this.item, required this.extent});

  final GalleryItem item;
  final double extent;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final pixels = (extent * MediaQuery.devicePixelRatioOf(context)).round();
    return ColoredBox(
      color: theme.colorScheme.surfaceContainerHighest,
      child: Image.file(
        File(item.absolutePath),
        cacheWidth: pixels,
        fit: BoxFit.cover,
        width: double.infinity,
        height: double.infinity,
        gaplessPlayback: true,
        semanticLabel: item.fileName,
        errorBuilder: (_, _, _) => Center(
          child: Icon(
            Icons.broken_image_outlined,
            color: theme.colorScheme.onSurfaceVariant,
          ),
        ),
      ),
    );
  }
}

class _VideoPlaceholder extends StatelessWidget {
  const _VideoPlaceholder({required this.iconSize});

  final double iconSize;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return ColoredBox(
      color: theme.colorScheme.surfaceContainerHighest,
      child: Center(
        child: Icon(
          Icons.play_circle_outline_rounded,
          size: iconSize,
          color: theme.colorScheme.onSurfaceVariant,
        ),
      ),
    );
  }
}
