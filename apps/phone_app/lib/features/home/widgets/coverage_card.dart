import 'package:flutter/material.dart';
import 'package:get/get.dart';

import '/core/themes/design_tokens.dart';
import '/core/themes/memories_tokens.dart';
import '/core/utils/helper/format_helper.dart';
import '/core/utils/string_manager.dart';
import '/features/home/coverage_card_model.dart';
import '/features/widgets/status_chip.dart';

/// The home screen's first card: the coverage sentence, the laptop, what is left, the status.
class CoverageCard extends StatelessWidget {
  const CoverageCard({
    super.key,
    required this.model,
    required this.languageCode,
    this.onAllowAllPhotos,
  });

  final CoverageCardModel model;
  final String languageCode;
  final VoidCallback? onAllowAllPhotos;

  @override
  Widget build(BuildContext context) {
    final tokens = context.tokens;
    final theme = Theme.of(context);
    final text = theme.textTheme;
    final headlinePair = pairFor(tokens, model.headlineTone);

    return Card(
      child: Padding(
        padding: EdgeInsetsDirectional.all(tokens.cardPadding),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                if (model.showCheck) ...[
                  Container(
                    key: const ValueKey('coverage-check'),
                    decoration: BoxDecoration(
                      color: headlinePair.surface,
                      shape: BoxShape.circle,
                    ),
                    padding: EdgeInsetsDirectional.all(
                      DesignTokens.spacingScale[0],
                    ),
                    child: Icon(
                      Icons.check_rounded,
                      size: tokens.iconRegular,
                      color: headlinePair.onSurface,
                    ),
                  ),
                  SizedBox(width: tokens.iconLabelGap),
                ],
                Expanded(
                  child: Text(
                    model.headline,
                    key: const ValueKey('coverage-headline'),
                    style: text.headlineSmall,
                  ),
                ),
              ],
            ),
            if (model.laptopLine != null) ...[
              SizedBox(height: DesignTokens.spacingScale[0]),
              Text(
                model.laptopLine!,
                style: text.bodyLarge?.copyWith(
                  color: theme.colorScheme.onSurfaceVariant,
                ),
              ),
            ],
            if (model.remainingPhotos != null) ...[
              SizedBox(height: tokens.contentGap),
              _Remaining(
                key: const ValueKey('remaining-photos'),
                count: model.remainingPhotos!,
                label: model.remainingPhotos == 1 && languageCode != 'ar'
                    ? StringManager.remainingPhotoLabel.tr
                    : StringManager.remainingPhotosLabel.tr,
                languageCode: languageCode,
              ),
            ],
            if (model.remainingVideos != null) ...[
              SizedBox(height: DesignTokens.spacingScale[1]),
              _Remaining(
                key: const ValueKey('remaining-videos'),
                count: model.remainingVideos!,
                label: model.remainingVideos == 1 && languageCode != 'ar'
                    ? StringManager.remainingVideoLabel.tr
                    : StringManager.remainingVideosLabel.tr,
                languageCode: languageCode,
              ),
            ],
            SizedBox(height: tokens.contentGap),
            Wrap(
              crossAxisAlignment: WrapCrossAlignment.center,
              spacing: tokens.iconLabelGap,
              runSpacing: DesignTokens.spacingScale[0],
              children: [
                if (model.statusLabel != null)
                  StatusChip(label: model.statusLabel!, tone: model.statusTone),
                Text(
                  model.statusText,
                  key: const ValueKey('coverage-status'),
                  style: text.bodySmall?.copyWith(
                    color: pairFor(tokens, model.statusTone).onSurface,
                  ),
                ),
              ],
            ),
            if (model.notes.isNotEmpty) ...[
              SizedBox(height: tokens.contentGap),
              _Notes(
                notes: model.notes,
                onAllowAllPhotos: model.showAllowAccess
                    ? onAllowAllPhotos
                    : null,
              ),
            ],
          ],
        ),
      ),
    );
  }
}

class _Remaining extends StatelessWidget {
  const _Remaining({
    super.key,
    required this.count,
    required this.label,
    required this.languageCode,
  });

  final int count;
  final String label;
  final String languageCode;

  @override
  Widget build(BuildContext context) {
    final text = Theme.of(context).textTheme;
    return Wrap(
      crossAxisAlignment: WrapCrossAlignment.end,
      spacing: context.tokens.iconLabelGap,
      children: [
        Text(formatCount(count, languageCode), style: text.displaySmall),
        Text(label, style: text.bodyLarge),
      ],
    );
  }
}

class _Notes extends StatelessWidget {
  const _Notes({required this.notes, this.onAllowAllPhotos});

  final List<String> notes;
  final VoidCallback? onAllowAllPhotos;

  @override
  Widget build(BuildContext context) {
    final tokens = context.tokens;
    final pair = tokens.pending;
    return Container(
      key: const ValueKey('coverage-notes'),
      decoration: BoxDecoration(
        color: pair.surface,
        borderRadius: BorderRadius.circular(tokens.radiusButton),
      ),
      padding: EdgeInsetsDirectional.all(tokens.contentGap),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          for (final text in notes)
            Padding(
              padding: EdgeInsetsDirectional.only(
                bottom: DesignTokens.spacingScale[0],
              ),
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Icon(
                    Icons.error_outline_rounded,
                    size: tokens.iconStatus,
                    color: pair.onSurface,
                  ),
                  SizedBox(width: tokens.iconLabelGap),
                  Expanded(
                    child: Text(
                      text,
                      style: Theme.of(
                        context,
                      ).textTheme.bodySmall?.copyWith(color: pair.onSurface),
                    ),
                  ),
                ],
              ),
            ),
          if (onAllowAllPhotos != null)
            Align(
              alignment: AlignmentDirectional.centerEnd,
              child: TextButton(
                onPressed: onAllowAllPhotos,
                child: Text(StringManager.allowAllPhotos.tr),
              ),
            ),
        ],
      ),
    );
  }
}
