import 'package:flutter/material.dart';

import 'package:laptop_app/core/themes/token_values.dart';

/// Brand tokens that `ColorScheme` and `TextTheme` have no slot for: status colours, spacing,
/// radii, icon sizes, layout. Read it with `context.tokens`.
@immutable
class MemoriesTokens extends ThemeExtension<MemoriesTokens> {
  const MemoriesTokens({required this.status});

  static const MemoriesTokens light = MemoriesTokens(
    status: TokenValues.lightStatus,
  );
  static const MemoriesTokens dark = MemoriesTokens(
    status: TokenValues.darkStatus,
  );

  final StatusPalette status;

  double get pageMobile => TokenValues.pageMobile;
  double get pageDesktop => TokenValues.pageDesktop;
  double get cardPadding => TokenValues.cardPadding;
  double get sectionGap => TokenValues.sectionGap;
  double get contentGap => TokenValues.contentGap;
  double get iconLabelGap => TokenValues.iconLabelGap;
  double get spacingXs => TokenValues.spacingXs;
  double get radiusCard => TokenValues.radiusCard;
  double get radiusButton => TokenValues.radiusButton;
  double get radiusStatusChip => TokenValues.radiusStatusChip;
  double get iconStatus => TokenValues.iconStatus;
  double get iconRegular => TokenValues.iconRegular;
  double get contentMaxWidth => TokenValues.contentMaxWidth;
  double get twoColumnBreakpoint => TokenValues.twoColumnBreakpoint;
  double get targetMinSize => TokenValues.targetMinSize;
  double get qrSize => TokenValues.qrSize;

  @override
  MemoriesTokens copyWith({StatusPalette? status}) =>
      MemoriesTokens(status: status ?? this.status);

  @override
  MemoriesTokens lerp(MemoriesTokens? other, double t) {
    if (other == null) return this;
    return MemoriesTokens(
      status: StatusPalette(
        verified: StatusColors.lerp(status.verified, other.status.verified, t),
        copying: StatusColors.lerp(status.copying, other.status.copying, t),
        pending: StatusColors.lerp(status.pending, other.status.pending, t),
        error: StatusColors.lerp(status.error, other.status.error, t),
      ),
    );
  }
}

extension MemoriesTokensContext on BuildContext {
  MemoriesTokens get tokens =>
      Theme.of(this).extension<MemoriesTokens>() ?? MemoriesTokens.light;
}
