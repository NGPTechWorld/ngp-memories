import 'dart:convert';
import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:laptop_app/core/themes/memories_tokens.dart';
import 'package:laptop_app/core/themes/theme_manager.dart';
import 'package:laptop_app/core/themes/token_values.dart';

/// The brand JSON is the source of truth: every value the app uses must equal it.
void main() {
  // `flutter test` runs in the package folder; the tokens live two levels up.
  final tokens =
      jsonDecode(File('../../ngp-memories.tokens.json').readAsStringSync())
          as Map<String, Object?>;
  Map<String, Object?> at(Object? value) => value! as Map<String, Object?>;
  final themes = at(tokens['themes']);

  Color hex(Object? value) =>
      Color(int.parse('FF${(value! as String).substring(1)}', radix: 16));

  Map<String, Color> schemeColors(ColorScheme scheme) => {
    'primary': scheme.primary,
    'onPrimary': scheme.onPrimary,
    'primaryContainer': scheme.primaryContainer,
    'onPrimaryContainer': scheme.onPrimaryContainer,
    'secondary': scheme.secondary,
    'onSecondary': scheme.onSecondary,
    'surface': scheme.surface,
    'onSurface': scheme.onSurface,
    'surfaceContainer': scheme.surfaceContainer,
    'onSurfaceVariant': scheme.onSurfaceVariant,
    'outline': scheme.outline,
    'error': scheme.error,
    'onError': scheme.onError,
    'errorContainer': scheme.errorContainer,
    'onErrorContainer': scheme.onErrorContainer,
  };

  for (final mode in ['light', 'dark']) {
    group('$mode theme', () {
      final json = at(themes[mode]);
      final brightness = mode == 'light' ? Brightness.light : Brightness.dark;
      final theme = ThemeManager.build(brightness, 'ar');

      test('ColorScheme equals the JSON, role by role', () {
        final jsonScheme = at(json['colorScheme']);
        final actual = schemeColors(theme.colorScheme);
        expect(actual.keys.toSet(), jsonScheme.keys.toSet());
        for (final role in jsonScheme.keys) {
          expect(actual[role], hex(jsonScheme[role]), reason: role);
        }
        expect(theme.brightness, brightness);
      });

      test('status colours equal the JSON', () {
        final status = at(json['status']);
        final palette = theme.extension<MemoriesTokens>()!.status;
        final actual = {
          'verified': palette.verified,
          'copying': palette.copying,
          'pending': palette.pending,
          'error': palette.error,
        };
        expect(actual.keys.toSet(), status.keys.toSet());
        for (final name in status.keys) {
          expect(actual[name]!.surface, hex(at(status[name])['surface']));
          expect(actual[name]!.onSurface, hex(at(status[name])['onSurface']));
        }
      });

      test('canvas is surface, cards are surfaceContainer', () {
        expect(theme.scaffoldBackgroundColor, theme.colorScheme.surface);
        expect(theme.cardTheme.color, theme.colorScheme.surfaceContainer);
        expect(theme.focusColor, theme.colorScheme.outline);
      });
    });
  }

  test('text styles equal the JSON for each locale', () {
    final typography = at(tokens['typography']);
    final styles = at(typography['styles']);
    final locales = at(typography['locales']);
    for (final locale in ['ar', 'en']) {
      final theme = ThemeManager.build(Brightness.light, locale);
      final text = theme.textTheme;
      final byName = {
        'headlineSmall': text.headlineSmall,
        'titleMedium': text.titleMedium,
        'bodyLarge': text.bodyLarge,
        'bodySmall': text.bodySmall,
        'labelLarge': text.labelLarge,
        'displaySmall': text.displaySmall,
      };
      expect(byName.keys.toSet(), styles.keys.toSet());
      for (final name in styles.keys) {
        final json = at(styles[name]);
        final style = byName[name]!;
        expect(style.fontSize, json['fontSize'], reason: '$locale $name');
        expect(style.fontWeight!.value, json['fontWeight']);
        expect(style.height, at(json['height'])[locale]);
        expect(style.letterSpacing, json['letterSpacing']);
      }
      final localeJson = at(locales[locale]);
      expect(text.bodyLarge!.fontFamily, localeJson['fontFamily']);
      expect(
        text.bodyLarge!.fontFamilyFallback,
        localeJson['fontFamilyFallback'],
      );
    }
  });

  test('spacing, radii, icons, layout and brand icon equal the JSON', () {
    final spacing = at(tokens['spacing']);
    expect(TokenValues.spacingScale, spacing['scale']);
    expect(TokenValues.pageMobile, spacing['pageMobile']);
    expect(TokenValues.pageDesktop, spacing['pageDesktop']);
    expect(TokenValues.cardPadding, spacing['cardPadding']);
    expect(TokenValues.sectionGap, spacing['sectionGap']);
    expect(TokenValues.contentGap, spacing['contentGap']);
    expect(TokenValues.iconLabelGap, spacing['iconLabelGap']);

    final radii = at(tokens['radii']);
    expect(TokenValues.radiusCard, radii['card']);
    expect(TokenValues.radiusButton, radii['button']);
    expect(TokenValues.radiusInput, radii['input']);
    expect(TokenValues.radiusStatusChip, radii['statusChip']);

    final icons = at(tokens['iconography']);
    expect(TokenValues.iconStatus, at(icons['sizes'])['status']);
    expect(TokenValues.iconRegular, at(icons['sizes'])['regular']);
    expect(TokenValues.iconStrokeWidth, icons['strokeWidth']);

    final layout = at(tokens['layout']);
    expect(TokenValues.contentMaxWidth, layout['contentMaxWidth']);
    expect(TokenValues.twoColumnBreakpoint, layout['twoColumnBreakpoint']);
    expect(TokenValues.targetMinSize, layout['targetMinSize']);
    expect(TokenValues.focusStrokeWidth, layout['focusStrokeWidth']);

    final brandIcon = at(tokens['brandIcon']);
    expect(TokenValues.brandIconBackground, hex(brandIcon['background']));
    expect(TokenValues.brandIconFrontCard, hex(brandIcon['frontCard']));
    expect(TokenValues.brandIconRearCard, hex(brandIcon['rearCard']));
  });
}
