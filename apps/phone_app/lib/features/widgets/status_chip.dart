import 'package:flutter/material.dart';

import '/core/themes/design_tokens.dart';
import '/core/themes/memories_tokens.dart';

/// Which brand status colour pair a piece of UI uses.
enum CardTone { verified, copying, pending, failed }

StatusPair pairFor(MemoriesTokens tokens, CardTone tone) => switch (tone) {
  CardTone.verified => tokens.verified,
  CardTone.copying => tokens.copying,
  CardTone.pending => tokens.pending,
  CardTone.failed => tokens.failed,
};

IconData iconFor(CardTone tone) => switch (tone) {
  CardTone.verified => Icons.check_rounded,
  CardTone.copying => Icons.sync_rounded,
  CardTone.pending => Icons.schedule_rounded,
  CardTone.failed => Icons.priority_high_rounded,
};

/// A fully rounded status badge: icon and label in the status `onSurface` colour.
class StatusChip extends StatelessWidget {
  const StatusChip({super.key, required this.label, required this.tone});

  final String label;
  final CardTone tone;

  @override
  Widget build(BuildContext context) {
    final tokens = context.tokens;
    final pair = pairFor(tokens, tone);
    return Container(
      decoration: BoxDecoration(
        color: pair.surface,
        borderRadius: BorderRadius.circular(tokens.radiusStatusChip),
      ),
      padding: EdgeInsetsDirectional.symmetric(
        horizontal: DesignTokens.spacingScale[2],
        vertical: DesignTokens.spacingScale[0],
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(iconFor(tone), size: tokens.iconStatus, color: pair.onSurface),
          SizedBox(width: tokens.iconLabelGap),
          Text(
            label,
            style: Theme.of(
              context,
            ).textTheme.labelLarge?.copyWith(color: pair.onSurface),
          ),
        ],
      ),
    );
  }
}
