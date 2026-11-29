import 'dart:typed_data';

import 'package:flutter/material.dart';
import 'package:memories_core/memories_core.dart';

import '/core/themes/memories_tokens.dart';
import '/data/entity/laptop_file_entity.dart';
import '/features/laptop_files/laptop_files_controller.dart';
import '/features/widgets/status_chip.dart';

/// One file: thumbnail (or placeholder), name, date, size and status chip.
class LaptopFileTile extends StatelessWidget {
  const LaptopFileTile({
    super.key,
    required this.file,
    required this.controller,
  });

  final LaptopFileEntity file;
  final LaptopFilesController controller;

  @override
  Widget build(BuildContext context) {
    final tokens = context.tokens;
    final text = Theme.of(context).textTheme;
    final muted = Theme.of(context).colorScheme.onSurfaceVariant;
    return Padding(
      key: ValueKey('file-${file.localId}'),
      padding: EdgeInsetsDirectional.only(bottom: tokens.iconLabelGap),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          _Thumbnail(file: file, controller: controller),
          SizedBox(width: tokens.contentGap),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    Icon(
                      file.type == MediaType.video
                          ? Icons.videocam_outlined
                          : Icons.photo_outlined,
                      size: tokens.iconStatus,
                      color: muted,
                    ),
                    SizedBox(width: tokens.iconLabelGap),
                    Expanded(
                      child: Text(
                        file.filename,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: text.bodyLarge,
                      ),
                    ),
                  ],
                ),
                Text(
                  '${controller.dateLabel(file)} · ${controller.sizeLabel(file)}',
                  style: text.bodyMedium?.copyWith(color: muted),
                ),
                SizedBox(height: tokens.iconLabelGap / 2),
                StatusChip(
                  label: controller.statusLabel(file.status),
                  tone: controller.statusTone(file.status),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

class _Thumbnail extends StatelessWidget {
  const _Thumbnail({required this.file, required this.controller});

  final LaptopFileEntity file;
  final LaptopFilesController controller;

  @override
  Widget build(BuildContext context) {
    final tokens = context.tokens;
    final size = tokens.targetMinSize * 1.25;
    final scheme = Theme.of(context).colorScheme;
    final placeholder = Icon(
      file.onPhone
          ? (file.type == MediaType.video
                ? Icons.videocam_outlined
                : Icons.photo_outlined)
          : Icons.laptop_outlined,
      size: tokens.iconRegular,
      color: scheme.onSurfaceVariant,
    );
    final future = controller.thumbnail(file);
    return ClipRRect(
      borderRadius: BorderRadius.circular(tokens.radiusButton),
      child: Container(
        width: size,
        height: size,
        color: scheme.surfaceContainerHighest,
        alignment: Alignment.center,
        child: future == null
            ? placeholder
            : FutureBuilder<Uint8List?>(
                future: future,
                builder: (context, snapshot) {
                  final bytes = snapshot.data;
                  if (bytes == null) return placeholder;
                  return Image.memory(
                    bytes,
                    width: size,
                    height: size,
                    fit: BoxFit.cover,
                    gaplessPlayback: true,
                    errorBuilder: (_, _, _) => placeholder,
                  );
                },
              ),
      ),
    );
  }
}
