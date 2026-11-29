import 'package:flutter/material.dart';

import '/core/themes/memories_tokens.dart';
import '/features/widgets/status_chip.dart';

/// A short message in a status colour pair, with an optional action.
class NoticeBanner extends StatelessWidget {
  const NoticeBanner({
    super.key,
    required this.text,
    required this.tone,
    this.actionLabel,
    this.onAction,
  });

  final String text;
  final CardTone tone;
  final String? actionLabel;
  final VoidCallback? onAction;

  @override
  Widget build(BuildContext context) {
    final tokens = context.tokens;
    final pair = pairFor(tokens, tone);
    return Container(
      decoration: BoxDecoration(
        color: pair.surface,
        borderRadius: BorderRadius.circular(tokens.radiusButton),
      ),
      padding: EdgeInsetsDirectional.all(tokens.contentGap),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        mainAxisSize: MainAxisSize.min,
        children: [
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Icon(
                iconFor(tone),
                size: tokens.iconStatus,
                color: pair.onSurface,
              ),
              SizedBox(width: tokens.iconLabelGap),
              Expanded(
                child: Text(
                  text,
                  style: Theme.of(
                    context,
                  ).textTheme.bodyLarge?.copyWith(color: pair.onSurface),
                ),
              ),
            ],
          ),
          if (actionLabel != null && onAction != null)
            Align(
              alignment: AlignmentDirectional.centerEnd,
              child: TextButton(onPressed: onAction, child: Text(actionLabel!)),
            ),
        ],
      ),
    );
  }
}
