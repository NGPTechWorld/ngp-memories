import 'package:flutter/material.dart';
import 'package:get/get.dart';

import 'package:laptop_app/core/themes/memories_tokens.dart';
import 'package:laptop_app/core/themes/token_values.dart';
import 'package:laptop_app/core/utils/string_manager.dart';

/// The four brand statuses. Each has its own colour pair, icon and name (never colour alone).
enum StatusKind { verified, copying, pending, error }

extension StatusKindStyle on StatusKind {
  StatusColors colors(MemoriesTokens tokens) => switch (this) {
    StatusKind.verified => tokens.status.verified,
    StatusKind.copying => tokens.status.copying,
    StatusKind.pending => tokens.status.pending,
    StatusKind.error => tokens.status.error,
  };

  /// The check mark is reserved for verified (brand guide).
  IconData get icon => switch (this) {
    StatusKind.verified => Icons.check_circle_outline_rounded,
    StatusKind.copying => Icons.sync_rounded,
    StatusKind.pending => Icons.schedule_rounded,
    StatusKind.error => Icons.error_outline_rounded,
  };

  String get labelKey => switch (this) {
    StatusKind.verified => StringManager.chipVerified,
    StatusKind.copying => StringManager.chipCopying,
    StatusKind.pending => StringManager.chipPending,
    StatusKind.error => StringManager.chipError,
  };
}

class StatusChip extends StatelessWidget {
  const StatusChip({super.key, required this.kind, this.label});

  final StatusKind kind;

  /// Defaults to the status name.
  final String? label;

  @override
  Widget build(BuildContext context) {
    final tokens = context.tokens;
    final colors = kind.colors(tokens);
    return Container(
      padding: EdgeInsetsDirectional.symmetric(
        horizontal: tokens.iconLabelGap + tokens.spacingXs,
        vertical: tokens.spacingXs,
      ),
      decoration: BoxDecoration(
        color: colors.surface,
        borderRadius: BorderRadius.circular(tokens.radiusStatusChip),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(kind.icon, size: tokens.iconStatus, color: colors.onSurface),
          SizedBox(width: tokens.iconLabelGap),
          Flexible(
            child: Text(
              label ?? kind.labelKey.tr,
              style: Theme.of(
                context,
              ).textTheme.labelLarge?.copyWith(color: colors.onSurface),
            ),
          ),
        ],
      ),
    );
  }
}

/// A full-width note in a status colour (e.g. "certificate replaced").
class StatusBanner extends StatelessWidget {
  const StatusBanner({
    super.key,
    required this.kind,
    required this.message,
    this.action,
  });

  final StatusKind kind;
  final String message;

  /// E.g. a dismiss button at the end of the banner.
  final Widget? action;

  @override
  Widget build(BuildContext context) {
    final tokens = context.tokens;
    final colors = kind.colors(tokens);
    return Container(
      width: double.infinity,
      padding: EdgeInsetsDirectional.all(tokens.contentGap),
      decoration: BoxDecoration(
        color: colors.surface,
        borderRadius: BorderRadius.circular(TokenValues.radiusButton),
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Icon(kind.icon, size: tokens.iconRegular, color: colors.onSurface),
          SizedBox(width: tokens.iconLabelGap),
          Expanded(
            child: Text(
              message,
              style: Theme.of(
                context,
              ).textTheme.bodyLarge?.copyWith(color: colors.onSurface),
            ),
          ),
          if (action != null) ...[
            SizedBox(width: tokens.iconLabelGap),
            action!,
          ],
        ],
      ),
    );
  }
}
