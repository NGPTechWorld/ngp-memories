import 'package:flutter/material.dart';

/// Values from `ngp-memories.tokens.json` (brand source of truth). A test compares every value
/// here with the JSON, so edit both together.
abstract final class TokenValues {
  static const ColorScheme lightScheme = ColorScheme(
    brightness: Brightness.light,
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
  );

  static const ColorScheme darkScheme = ColorScheme(
    brightness: Brightness.dark,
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
  );

  static const StatusPalette lightStatus = StatusPalette(
    verified: StatusColors(Color(0xFFE0EEE8), Color(0xFF215544)),
    copying: StatusColors(Color(0xFFE8EFF5), Color(0xFF335571)),
    pending: StatusColors(Color(0xFFFAEBD2), Color(0xFF754A10)),
    error: StatusColors(Color(0xFFF8E4E4), Color(0xFF972F39)),
  );

  static const StatusPalette darkStatus = StatusPalette(
    verified: StatusColors(Color(0xFF213C33), Color(0xFFBCE4D0)),
    copying: StatusColors(Color(0xFF273844), Color(0xFFBBD9F0)),
    pending: StatusColors(Color(0xFF433421), Color(0xFFF4D29C)),
    error: StatusColors(Color(0xFF48292D), Color(0xFFF6ABA9)),
  );

  static const Color brandIconBackground = Color(0xFF164C42);
  static const Color brandIconFrontCard = Color(0xFFFBF7EF);
  static const Color brandIconRearCard = Color(0xFFB8CCA9);

  static const String arabicFontFamily = 'IBM Plex Sans Arabic';
  static const String latinFontFamily = 'IBM Plex Sans';

  static const Map<String, TypeToken> typeStyles = {
    'headlineSmall': TypeToken(24, FontWeight.w600, 1.5, 1.33),
    'titleMedium': TypeToken(18, FontWeight.w600, 1.5, 1.33),
    'bodyLarge': TypeToken(16, FontWeight.w400, 1.625, 1.5),
    'bodySmall': TypeToken(13, FontWeight.w400, 1.6, 1.45),
    'labelLarge': TypeToken(14, FontWeight.w500, 1.5, 1.4),
    'displaySmall': TypeToken(32, FontWeight.w600, 1.25, 1.25),
  };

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

  /// Smallest step of the spacing scale, for tight gaps inside one row.
  static double get spacingXs => spacingScale[0];

  /// Side of the pairing QR code. Not a brand token: the size a phone camera reads from about
  /// half a metre.
  static const double qrSize = 220;
}

class TypeToken {
  const TypeToken(this.fontSize, this.fontWeight, this.heightAr, this.heightEn);

  final double fontSize;
  final FontWeight fontWeight;
  final double heightAr;
  final double heightEn;
}

/// One status: background ([surface]) and the label + icon colour on it ([onSurface]).
class StatusColors {
  const StatusColors(this.surface, this.onSurface);

  final Color surface;
  final Color onSurface;

  static StatusColors lerp(StatusColors a, StatusColors b, double t) =>
      StatusColors(
        Color.lerp(a.surface, b.surface, t)!,
        Color.lerp(a.onSurface, b.onSurface, t)!,
      );
}

class StatusPalette {
  const StatusPalette({
    required this.verified,
    required this.copying,
    required this.pending,
    required this.error,
  });

  final StatusColors verified;
  final StatusColors copying;
  final StatusColors pending;
  final StatusColors error;
}
