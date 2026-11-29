import 'dart:ui' show lerpDouble;

import 'package:flutter/material.dart';

import '/core/themes/design_tokens.dart';

/// Brand values that `ThemeData` has no slot for: status colours, spacing, radii, icon sizes.
@immutable
class MemoriesTokens extends ThemeExtension<MemoriesTokens> {
  const MemoriesTokens({
    required this.verified,
    required this.copying,
    required this.pending,
    required this.failed,
    this.pagePadding = DesignTokens.pageMobile,
    this.cardPadding = DesignTokens.cardPadding,
    this.sectionGap = DesignTokens.sectionGap,
    this.contentGap = DesignTokens.contentGap,
    this.iconLabelGap = DesignTokens.iconLabelGap,
    this.radiusCard = DesignTokens.radiusCard,
    this.radiusButton = DesignTokens.radiusButton,
    this.radiusInput = DesignTokens.radiusInput,
    this.radiusStatusChip = DesignTokens.radiusStatusChip,
    this.iconStatus = DesignTokens.iconStatus,
    this.iconRegular = DesignTokens.iconRegular,
    this.targetMinSize = DesignTokens.targetMinSize,
    this.focusStrokeWidth = DesignTokens.focusStrokeWidth,
  });

  factory MemoriesTokens.from(ColorTokens colors) => MemoriesTokens(
    verified: colors.verified,
    copying: colors.copying,
    pending: colors.pending,
    failed: colors.failed,
  );

  final StatusPair verified;
  final StatusPair copying;
  final StatusPair pending;
  final StatusPair failed;
  final double pagePadding;
  final double cardPadding;
  final double sectionGap;
  final double contentGap;
  final double iconLabelGap;
  final double radiusCard;
  final double radiusButton;
  final double radiusInput;
  final double radiusStatusChip;
  final double iconStatus;
  final double iconRegular;
  final double targetMinSize;
  final double focusStrokeWidth;

  @override
  MemoriesTokens copyWith({
    StatusPair? verified,
    StatusPair? copying,
    StatusPair? pending,
    StatusPair? failed,
  }) => MemoriesTokens(
    verified: verified ?? this.verified,
    copying: copying ?? this.copying,
    pending: pending ?? this.pending,
    failed: failed ?? this.failed,
    pagePadding: pagePadding,
    cardPadding: cardPadding,
    sectionGap: sectionGap,
    contentGap: contentGap,
    iconLabelGap: iconLabelGap,
    radiusCard: radiusCard,
    radiusButton: radiusButton,
    radiusInput: radiusInput,
    radiusStatusChip: radiusStatusChip,
    iconStatus: iconStatus,
    iconRegular: iconRegular,
    targetMinSize: targetMinSize,
    focusStrokeWidth: focusStrokeWidth,
  );

  @override
  MemoriesTokens lerp(MemoriesTokens? other, double t) {
    if (other == null) return this;
    StatusPair pair(StatusPair a, StatusPair b) => StatusPair(
      Color.lerp(a.surface, b.surface, t)!,
      Color.lerp(a.onSurface, b.onSurface, t)!,
    );
    double number(double a, double b) => lerpDouble(a, b, t)!;
    return MemoriesTokens(
      verified: pair(verified, other.verified),
      copying: pair(copying, other.copying),
      pending: pair(pending, other.pending),
      failed: pair(failed, other.failed),
      pagePadding: number(pagePadding, other.pagePadding),
      cardPadding: number(cardPadding, other.cardPadding),
      sectionGap: number(sectionGap, other.sectionGap),
      contentGap: number(contentGap, other.contentGap),
      iconLabelGap: number(iconLabelGap, other.iconLabelGap),
      radiusCard: number(radiusCard, other.radiusCard),
      radiusButton: number(radiusButton, other.radiusButton),
      radiusInput: number(radiusInput, other.radiusInput),
      radiusStatusChip: number(radiusStatusChip, other.radiusStatusChip),
      iconStatus: number(iconStatus, other.iconStatus),
      iconRegular: number(iconRegular, other.iconRegular),
      targetMinSize: number(targetMinSize, other.targetMinSize),
      focusStrokeWidth: number(focusStrokeWidth, other.focusStrokeWidth),
    );
  }
}

extension MemoriesTokensContext on BuildContext {
  MemoriesTokens get tokens => Theme.of(this).extension<MemoriesTokens>()!;
}
