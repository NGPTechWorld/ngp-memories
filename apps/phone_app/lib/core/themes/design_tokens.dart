import 'package:flutter/material.dart';

/// The values of `ngp-memories.tokens.json` (repo root of NGP Memories), as Dart constants.
///
/// `test/core/themes/theme_from_tokens_test.dart` reads the JSON file and fails when anything here
/// drifts from it, so edit the JSON first and then this file.
abstract class DesignTokens {
  static const light = ColorTokens(
    primary: Color(0xFF164C42),
    onPrimary: Color(0xFFFFFFFF),
    primaryContainer: Color(0xFFE0EEE8),
    onPrimaryContainer: Color(0xFF164C42),
    secondary: Color(0xFF805246),
    onSecondary: Color(0xFFFFFFFF),
    surface: Color(0xFFFBF7EF),
    onSurface: Color(0xFF262C27),
    surfaceContainer: Color(0xFFFFFDF8),
    onSurfaceVariant: Color(0xFF515B53),
    outline: Color(0xFF727A71),
    error: Color(0xFF972F39),
    onError: Color(0xFFFFFFFF),
    errorContainer: Color(0xFFF8E4E4),
    onErrorContainer: Color(0xFF972F39),
    verified: StatusPair(Color(0xFFE0EEE8), Color(0xFF215544)),
    copying: StatusPair(Color(0xFFE8EFF5), Color(0xFF335571)),
    pending: StatusPair(Color(0xFFFAEBD2), Color(0xFF754A10)),
    failed: StatusPair(Color(0xFFF8E4E4), Color(0xFF972F39)),
  );

  static const dark = ColorTokens(
    primary: Color(0xFF9DCCBC),
    onPrimary: Color(0xFF112E27),
    primaryContainer: Color(0xFF213C33),
    onPrimaryContainer: Color(0xFFBCE4D0),
    secondary: Color(0xFFE7B7A7),
    onSecondary: Color(0xFF3E271F),
    surface: Color(0xFF1B211E),
    onSurface: Color(0xFFF4F0E8),
    surfaceContainer: Color(0xFF262D28),
    onSurfaceVariant: Color(0xFFBBC4BA),
    outline: Color(0xFF8A988F),
    error: Color(0xFFF6ABA9),
    onError: Color(0xFF451B21),
    errorContainer: Color(0xFF48292D),
    onErrorContainer: Color(0xFFF6ABA9),
    verified: StatusPair(Color(0xFF213C33), Color(0xFFBCE4D0)),
    copying: StatusPair(Color(0xFF273844), Color(0xFFBBD9F0)),
    pending: StatusPair(Color(0xFF433421), Color(0xFFF4D29C)),
    failed: StatusPair(Color(0xFF48292D), Color(0xFFF6ABA9)),
  );

  static const brandIconBackground = Color(0xFF164C42);
  static const brandIconFrontCard = Color(0xFFFBF7EF);
  static const brandIconRearCard = Color(0xFFB8CCA9);

  static const fontFamilyArabic = 'IBM Plex Sans Arabic';
  static const fontFamilyLatin = 'IBM Plex Sans';

  /// Per style: size, weight, line height in Arabic, line height in English.
  static const headlineSmall = TypeToken(24, FontWeight.w600, 1.5, 1.33);
  static const titleMedium = TypeToken(18, FontWeight.w600, 1.5, 1.33);
  static const bodyLarge = TypeToken(16, FontWeight.w400, 1.625, 1.5);
  static const bodySmall = TypeToken(13, FontWeight.w400, 1.6, 1.45);
  static const labelLarge = TypeToken(14, FontWeight.w500, 1.5, 1.4);
  static const displaySmall = TypeToken(32, FontWeight.w600, 1.25, 1.25);

  static const List<double> spacingScale = [4, 8, 12, 16, 20, 24, 32, 40, 48];
  static const double pageMobile = 20;
  static const double pageDesktop = 32;
  static const double cardPadding = 24;
  static const double sectionGap = 24;
  static const double contentGap = 16;
  static const double iconLabelGap = 8;

  static const double radiusCard = 20;
  static const double radiusButton = 12;
  static const double radiusInput = 12;
  static const double radiusStatusChip = 999;

  static const double iconStatus = 20;
  static const double iconRegular = 24;
  static const double iconStrokeWidth = 1.75;

  static const double contentMaxWidth = 960;
  static const double twoColumnBreakpoint = 900;
  static const double targetMinSize = 48;
  static const double focusStrokeWidth = 2;
}

class StatusPair {
  const StatusPair(this.surface, this.onSurface);

  final Color surface;
  final Color onSurface;
}

class TypeToken {
  const TypeToken(this.fontSize, this.fontWeight, this.heightAr, this.heightEn);

  final double fontSize;
  final FontWeight fontWeight;
  final double heightAr;
  final double heightEn;
}

class ColorTokens {
  const ColorTokens({
    required this.primary,
    required this.onPrimary,
    required this.primaryContainer,
    required this.onPrimaryContainer,
    required this.secondary,
    required this.onSecondary,
    required this.surface,
    required this.onSurface,
    required this.surfaceContainer,
    required this.onSurfaceVariant,
    required this.outline,
    required this.error,
    required this.onError,
    required this.errorContainer,
    required this.onErrorContainer,
    required this.verified,
    required this.copying,
    required this.pending,
    required this.failed,
  });

  final Color primary;
  final Color onPrimary;
  final Color primaryContainer;
  final Color onPrimaryContainer;
  final Color secondary;
  final Color onSecondary;
  final Color surface;
  final Color onSurface;
  final Color surfaceContainer;
  final Color onSurfaceVariant;
  final Color outline;
  final Color error;
  final Color onError;
  final Color errorContainer;
  final Color onErrorContainer;
  final StatusPair verified;
  final StatusPair copying;
  final StatusPair pending;

  /// The `error` status of the JSON (named `failed` to keep it apart from [error]).
  final StatusPair failed;
}
