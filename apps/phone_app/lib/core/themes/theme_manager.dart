import 'package:flutter/material.dart';

import '/core/themes/design_tokens.dart';
import '/core/themes/memories_tokens.dart';

/// Builds `ThemeData` from [DesignTokens]: one per brightness and language, because the font
/// family and the line heights differ between Arabic and English.
abstract class ThemeManager {
  static ThemeData light(String languageCode) =>
      _build(DesignTokens.light, Brightness.light, languageCode);

  static ThemeData dark(String languageCode) =>
      _build(DesignTokens.dark, Brightness.dark, languageCode);

  static ColorScheme colorScheme(ColorTokens c, Brightness brightness) =>
      ColorScheme(
        brightness: brightness,
        primary: c.primary,
        onPrimary: c.onPrimary,
        primaryContainer: c.primaryContainer,
        onPrimaryContainer: c.onPrimaryContainer,
        secondary: c.secondary,
        onSecondary: c.onSecondary,
        surface: c.surface,
        onSurface: c.onSurface,
        surfaceContainer: c.surfaceContainer,
        onSurfaceVariant: c.onSurfaceVariant,
        outline: c.outline,
        error: c.error,
        onError: c.onError,
        errorContainer: c.errorContainer,
        onErrorContainer: c.onErrorContainer,
      );

  static String fontFamily(String languageCode) => languageCode == 'ar'
      ? DesignTokens.fontFamilyArabic
      : DesignTokens.fontFamilyLatin;

  static List<String> fontFallback(String languageCode) => languageCode == 'ar'
      ? const [DesignTokens.fontFamilyLatin]
      : const [DesignTokens.fontFamilyArabic];

  static TextTheme textTheme(String languageCode, Color color) {
    final isArabic = languageCode == 'ar';
    TextStyle style(TypeToken token) => TextStyle(
      fontFamily: fontFamily(languageCode),
      fontFamilyFallback: fontFallback(languageCode),
      fontSize: token.fontSize,
      fontWeight: token.fontWeight,
      height: isArabic ? token.heightAr : token.heightEn,
      letterSpacing: 0,
      color: color,
    );
    return TextTheme(
      displaySmall: style(DesignTokens.displaySmall),
      headlineSmall: style(DesignTokens.headlineSmall),
      titleMedium: style(DesignTokens.titleMedium),
      bodyLarge: style(DesignTokens.bodyLarge),
      bodyMedium: style(DesignTokens.bodyLarge),
      bodySmall: style(DesignTokens.bodySmall),
      labelLarge: style(DesignTokens.labelLarge),
    );
  }

  static ThemeData _build(
    ColorTokens colors,
    Brightness brightness,
    String languageCode,
  ) {
    final scheme = colorScheme(colors, brightness);
    final text = textTheme(languageCode, colors.onSurface);
    final buttonShape = RoundedRectangleBorder(
      borderRadius: BorderRadius.circular(DesignTokens.radiusButton),
    );
    const minSize = Size(
      DesignTokens.targetMinSize,
      DesignTokens.targetMinSize,
    );
    return ThemeData(
      useMaterial3: true,
      brightness: brightness,
      colorScheme: scheme,
      fontFamily: fontFamily(languageCode),
      textTheme: text,
      canvasColor: colors.surface,
      scaffoldBackgroundColor: colors.surface,
      cardColor: colors.surfaceContainer,
      focusColor: colors.outline,
      cardTheme: CardThemeData(
        color: colors.surfaceContainer,
        elevation: 0,
        margin: EdgeInsets.zero,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(DesignTokens.radiusCard),
        ),
      ),
      appBarTheme: AppBarTheme(
        backgroundColor: colors.surface,
        foregroundColor: colors.onSurface,
        elevation: 0,
        scrolledUnderElevation: 0,
        titleTextStyle: text.titleMedium,
      ),
      filledButtonTheme: FilledButtonThemeData(
        style: FilledButton.styleFrom(
          minimumSize: minSize,
          shape: buttonShape,
          textStyle: text.labelLarge,
        ),
      ),
      outlinedButtonTheme: OutlinedButtonThemeData(
        style: OutlinedButton.styleFrom(
          minimumSize: minSize,
          shape: buttonShape,
          textStyle: text.labelLarge,
          side: BorderSide(color: colors.outline),
        ),
      ),
      textButtonTheme: TextButtonThemeData(
        style: TextButton.styleFrom(
          minimumSize: minSize,
          shape: buttonShape,
          textStyle: text.labelLarge,
        ),
      ),
      iconTheme: IconThemeData(
        size: DesignTokens.iconRegular,
        color: colors.onSurface,
      ),
      extensions: [MemoriesTokens.from(colors)],
    );
  }
}
