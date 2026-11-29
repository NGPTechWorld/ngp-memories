import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:get/get.dart';

import 'package:laptop_app/core/themes/memories_tokens.dart';
import 'package:laptop_app/core/utils/formatters.dart';
import 'package:laptop_app/core/utils/string_manager.dart';
import 'package:laptop_app/data/entity/gallery_item.dart';
import 'package:laptop_app/features/gallery/gallery_controller.dart';
import 'package:laptop_app/features/widgets/state_views.dart';

/// One file at full size: zoom with the wheel or a pinch, next / previous with the arrow keys
/// (mirrored in RTL), Escape closes. Videos show a placeholder and open in the default app.
class GalleryViewerPage extends StatefulWidget {
  const GalleryViewerPage({
    super.key,
    required this.items,
    required this.initialIndex,
    required this.controller,
  });

  final List<GalleryItem> items;
  final int initialIndex;
  final GalleryController controller;

  @override
  State<GalleryViewerPage> createState() => _GalleryViewerPageState();
}

class _GalleryViewerPageState extends State<GalleryViewerPage> {
  late int _index = widget.initialIndex.clamp(0, widget.items.length - 1);

  GalleryItem get _item => widget.items[_index];
  bool get _hasPrevious => _index > 0;
  bool get _hasNext => _index < widget.items.length - 1;

  void _previous() {
    if (_hasPrevious) setState(() => _index--);
  }

  void _next() {
    if (_hasNext) setState(() => _index++);
  }

  @override
  Widget build(BuildContext context) {
    final tokens = context.tokens;
    final theme = Theme.of(context);
    final rtl = Directionality.of(context) == TextDirection.rtl;
    final item = _item;
    final controller = widget.controller;
    final caption = [
      Formatters.dateTime(item.takenAt.toLocal(), controller.now.toLocal()),
      Formatters.fileSize(item.size),
      StringManager.galleryPosition.trParams({
        'index': Formatters.count(_index + 1),
        'total': Formatters.count(widget.items.length),
      }),
    ].join(' · ');
    return CallbackShortcuts(
      bindings: {
        // The arrow that points to the reading direction's end goes forward.
        const SingleActivator(LogicalKeyboardKey.arrowRight): rtl
            ? _previous
            : _next,
        const SingleActivator(LogicalKeyboardKey.arrowLeft): rtl
            ? _next
            : _previous,
        const SingleActivator(LogicalKeyboardKey.escape): () =>
            Navigator.of(context).maybePop(),
      },
      child: Focus(
        autofocus: true,
        child: MessageListener(
          message: controller.message,
          child: Scaffold(
            appBar: AppBar(
              title: Text(item.fileName, overflow: TextOverflow.ellipsis),
              leading: IconButton(
                tooltip: StringManager.actionClose.tr,
                icon: const Icon(Icons.close_rounded),
                onPressed: () => Navigator.of(context).maybePop(),
              ),
              actions: [
                IconButton(
                  tooltip: StringManager.actionOpenDefault.tr,
                  icon: const Icon(Icons.open_in_new_rounded),
                  onPressed: () => controller.openInDefaultApp(item),
                ),
                IconButton(
                  tooltip: StringManager.actionShowInFolder.tr,
                  icon: const Icon(Icons.folder_open_rounded),
                  onPressed: () => controller.showInFolder(item),
                ),
                SizedBox(width: tokens.iconLabelGap),
              ],
            ),
            body: Column(
              children: [
                Expanded(
                  child: Row(
                    children: [
                      _NavButton(
                        tooltip: StringManager.actionPrevious.tr,
                        icon: Icons.chevron_left_rounded,
                        onPressed: _hasPrevious ? _previous : null,
                      ),
                      Expanded(
                        child: item.isVideo
                            ? _VideoView(
                                onOpen: () => controller.openInDefaultApp(item),
                              )
                            : InteractiveViewer(
                                key: ValueKey(item.sha256),
                                maxScale: 8,
                                child: Center(
                                  child: Image.file(
                                    File(item.absolutePath),
                                    semanticLabel: item.fileName,
                                    errorBuilder: (_, _, _) => Text(
                                      StringManager.galleryFileMissing.tr,
                                      style: theme.textTheme.bodyLarge,
                                    ),
                                  ),
                                ),
                              ),
                      ),
                      _NavButton(
                        tooltip: StringManager.actionNext.tr,
                        icon: Icons.chevron_right_rounded,
                        onPressed: _hasNext ? _next : null,
                      ),
                    ],
                  ),
                ),
                Padding(
                  padding: EdgeInsetsDirectional.all(tokens.contentGap),
                  child: Text(
                    caption,
                    style: theme.textTheme.bodyMedium?.copyWith(
                      color: theme.colorScheme.onSurfaceVariant,
                    ),
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class _NavButton extends StatelessWidget {
  const _NavButton({
    required this.tooltip,
    required this.icon,
    required this.onPressed,
  });

  final String tooltip;
  final IconData icon;
  final VoidCallback? onPressed;

  @override
  Widget build(BuildContext context) => Padding(
    padding: EdgeInsetsDirectional.all(context.tokens.iconLabelGap),
    child: IconButton.filledTonal(
      tooltip: tooltip,
      // The chevrons match the text direction, so they mirror in RTL by themselves.
      icon: Icon(icon),
      onPressed: onPressed,
    ),
  );
}

class _VideoView extends StatelessWidget {
  const _VideoView({required this.onOpen});

  final VoidCallback onOpen;

  @override
  Widget build(BuildContext context) {
    final tokens = context.tokens;
    final theme = Theme.of(context);
    return Center(
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(
            Icons.play_circle_outline_rounded,
            size: tokens.iconRegular * 4,
            color: theme.colorScheme.onSurfaceVariant,
          ),
          SizedBox(height: tokens.contentGap),
          Text(StringManager.galleryVideoNote.tr),
          SizedBox(height: tokens.contentGap),
          FilledButton.icon(
            onPressed: onOpen,
            icon: const Icon(Icons.open_in_new_rounded),
            label: Text(StringManager.actionOpenDefault.tr),
          ),
        ],
      ),
    );
  }
}
