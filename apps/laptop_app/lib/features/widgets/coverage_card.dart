import 'package:flutter/material.dart';
import 'package:get/get.dart';

import 'package:laptop_app/core/themes/memories_tokens.dart';
import 'package:laptop_app/core/utils/formatters.dart';
import 'package:laptop_app/core/utils/string_manager.dart';
import 'package:laptop_app/features/widgets/coverage_card_model.dart';
import 'package:laptop_app/features/widgets/status_chip.dart';

/// One phone's answer to "up to which day could I restore today?", then what is left and what
/// is happening now.
class CoverageCard extends StatelessWidget {
  const CoverageCard({super.key, required this.model, this.footer});

  final CoverageCardModel model;

  /// E.g. last activity, under the basis note.
  final String? footer;

  @override
  Widget build(BuildContext context) {
    final tokens = context.tokens;
    final theme = Theme.of(context);
    final text = theme.textTheme;
    final muted = text.bodySmall?.copyWith(
      color: theme.colorScheme.onSurfaceVariant,
    );
    final verified = tokens.status.verified;
    return Card(
      child: Padding(
        padding: EdgeInsetsDirectional.all(tokens.cardPadding),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                if (model.isVerifiedHeadline) ...[
                  Padding(
                    padding: EdgeInsetsDirectional.only(top: tokens.spacingXs),
                    child: Icon(
                      Icons.check_circle_outline_rounded,
                      color: verified.onSurface,
                      size: tokens.iconRegular,
                    ),
                  ),
                  SizedBox(width: tokens.iconLabelGap),
                ],
                Expanded(
                  child: Text(model.headline, style: text.headlineSmall),
                ),
              ],
            ),
            SizedBox(height: tokens.spacingXs),
            Text(model.deviceLine, style: text.bodyLarge),
            if (model.permissionNote != null) ...[
              SizedBox(height: tokens.spacingXs),
              Row(
                children: [
                  Icon(
                    Icons.photo_library_outlined,
                    size: tokens.iconStatus,
                    color: tokens.status.pending.onSurface,
                  ),
                  SizedBox(width: tokens.iconLabelGap),
                  Expanded(
                    child: Text(
                      model.permissionNote!,
                      style: text.bodySmall?.copyWith(
                        color: tokens.status.pending.onSurface,
                      ),
                    ),
                  ),
                ],
              ),
            ],
            if (model.remainingPhotos > 0 || model.remainingVideos > 0) ...[
              SizedBox(height: tokens.contentGap),
              if (model.remainingPhotos > 0)
                _RemainingRow(
                  count: model.remainingPhotos,
                  label: StringManager.remainingPhotos.tr,
                ),
              if (model.remainingVideos > 0)
                _RemainingRow(
                  count: model.remainingVideos,
                  label: StringManager.remainingVideos.tr,
                ),
            ],
            if (model.chip != null || model.batchLine != null) ...[
              SizedBox(height: tokens.contentGap),
              Wrap(
                spacing: tokens.iconLabelGap,
                runSpacing: tokens.iconLabelGap,
                crossAxisAlignment: WrapCrossAlignment.center,
                children: [
                  if (model.chip != null) StatusChip(kind: model.chip!),
                  if (model.batchLine != null)
                    Text(model.batchLine!, style: text.bodyLarge),
                ],
              ),
            ],
            if (model.currentFraction != null) ...[
              SizedBox(height: tokens.iconLabelGap),
              Text(
                StringManager.progressCurrent.trParams({
                  'percent': Formatters.percent(model.currentFraction!),
                }),
                style: muted,
              ),
              SizedBox(height: tokens.spacingXs),
              ClipRRect(
                borderRadius: BorderRadius.circular(tokens.radiusStatusChip),
                child: LinearProgressIndicator(
                  value: model.currentFraction,
                  color: tokens.status.copying.onSurface,
                  backgroundColor: tokens.status.copying.surface,
                ),
              ),
            ],
            if (model.progressTimeLine != null) ...[
              SizedBox(height: tokens.spacingXs),
              Text(model.progressTimeLine!, style: muted),
            ],
            if (model.corruptLine != null) ...[
              SizedBox(height: tokens.iconLabelGap),
              Text(
                model.corruptLine!,
                style: text.bodySmall?.copyWith(
                  color: tokens.status.error.onSurface,
                ),
              ),
            ],
            SizedBox(height: tokens.contentGap),
            Text(StringManager.coverageBasis.tr, style: muted),
            if (model.inventoryLine != null)
              Text(model.inventoryLine!, style: muted),
            if (footer != null) Text(footer!, style: muted),
          ],
        ),
      ),
    );
  }
}

class _RemainingRow extends StatelessWidget {
  const _RemainingRow({required this.count, required this.label});

  final int count;
  final String label;

  @override
  Widget build(BuildContext context) {
    final text = Theme.of(context).textTheme;
    return Row(
      crossAxisAlignment: CrossAxisAlignment.baseline,
      textBaseline: TextBaseline.alphabetic,
      children: [
        Text(Formatters.count(count), style: text.displaySmall),
        SizedBox(width: context.tokens.iconLabelGap),
        Expanded(child: Text(label, style: text.bodyLarge)),
      ],
    );
  }
}
