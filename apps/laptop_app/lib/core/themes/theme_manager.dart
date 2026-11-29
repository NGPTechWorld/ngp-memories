import 'package:flutter/material.dart';

import 'package:laptop_app/core/themes/memories_tokens.dart';
import 'package:laptop_app/core/themes/token_values.dart';

/// Builds `ThemeData` from the brand tokens for a brightness and a language.
abstract final class ThemeManager {
  static ThemeData build(Brightness brightness, String languageCode) {
    final isDark = brightness == Brightness.dark;
    final scheme = isDark ? TokenValues.darkScheme : TokenValues.lightScheme;
    final isArabic = languageCode == 'ar';
    final family = isArabic
        ? TokenValues.arabicFontFamily
        : TokenValues.latinFontFamily;
    final fallback = [
      isArabic ? TokenValues.latinFontFamily : TokenValues.arabicFontFamily,
    ];
    final text = textTheme(languageCode, scheme.onSurface);
    final buttonShape = RoundedRectangleBorder(
      borderRadius: BorderRadius.circular(TokenValues.radiusButton),
    );
    const minSize = Size(TokenValues.targetMinSize, TokenValues.targetMinSize);
    final inputBorder = OutlineInputBorder(
      borderRadius: BorderRadius.circular(TokenValues.radiusInput),
    );
    return ThemeData(
      useMaterial3: true,
      brightness: brightness,
      colorScheme: scheme,
      fontFamily: family,
      fontFamilyFallback: fallback,
      textTheme: text,
      canvasColor: scheme.surface,
      scaffoldBackgroundColor: scheme.surface,
      cardColor: scheme.surfaceContainer,
      focusColor: scheme.outline,
      cardTheme: CardThemeData(
        color: scheme.surfaceContainer,
        elevation: 0,
        margin: EdgeInsets.zero,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(TokenValues.radiusCard),
        ),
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
        ),
      ),
      textButtonTheme: TextButtonThemeData(
        style: TextButton.styleFrom(
          minimumSize: minSize,
          shape: buttonShape,
          textStyle: text.labelLarge,
        ),
      ),
      inputDecorationTheme: InputDecorationTheme(
        border: inputBorder,
        enabledBorder: inputBorder,
        focusedBorder: inputBorder.copyWith(
          borderSide: BorderSide(
            color: scheme.primary,
            width: TokenValues.focusStrokeWidth,
          ),
        ),
      ),
      iconTheme: IconThemeData(
        size: TokenValues.iconRegular,
        color: scheme.onSurface,
      ),
      extensions: [isDark ? MemoriesTokens.dark : MemoriesTokens.light],
    );
  }

  static TextTheme textTheme(String languageCode, Color color) {
    final isArabic = languageCode == 'ar';
    TextStyle style(String name) {
      final token = TokenValues.typeStyles[name]!;
      return TextStyle(
        fontSize: token.fontSize,
        fontWeight: token.fontWeight,
        height: isArabic ? token.heightAr : token.heightEn,
        letterSpacing: 0,
        color: color,
      );
    }

    return TextTheme(
      displaySmall: style('displaySmall'),
      headlineSmall: style('headlineSmall'),
      titleMedium: style('titleMedium'),
      bodyLarge: style('bodyLarge'),
      bodyMedium: style('bodyLarge'),
      bodySmall: style('bodySmall'),
      labelLarge: style('labelLarge'),
    );
  }
}
