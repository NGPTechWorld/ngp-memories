import 'dart:convert';
import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:phone_app/core/themes/design_tokens.dart';
import 'package:phone_app/core/themes/memories_tokens.dart';
import 'package:phone_app/core/themes/theme_manager.dart';

/// The brand tokens file is the source of truth; the Dart theme must match it exactly.
void main() {
  final tokens =
      jsonDecode(File('../../ngp-memories.tokens.json').readAsStringSync())
          as Map<String, dynamic>;

  Color hex(String value) =>
      Color(int.parse('FF${value.substring(1)}', radix: 16));

  for (final mode in ['light', 'dark']) {
    group('$mode theme', () {
      final json = tokens['themes'][mode] as Map<String, dynamic>;
      final theme = mode == 'light'
          ? ThemeManager.light('ar')
          : ThemeManager.dark('ar');
      final scheme = theme.colorScheme;

      test('brightness', () {
        expect(scheme.brightness.name, json['brightness']);
      });

      test('ColorScheme equals colorScheme', () {
        final colors = json['colorScheme'] as Map<String, dynamic>;
        final actual = <String, Color>{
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
        expect(actual.keys.toSet(), colors.keys.toSet());
        for (final entry in colors.entries) {
          expect(
            actual[entry.key],
            hex(entry.value as String),
            reason: entry.key,
          );
        }
      });

      test('canvas is surface and cards are surfaceContainer', () {
        expect(theme.scaffoldBackgroundColor, scheme.surface);
        expect(theme.cardTheme.color, scheme.surfaceContainer);
        expect(theme.focusColor, scheme.outline);
      });

      test('status colours equal status', () {
        final status = json['status'] as Map<String, dynamic>;
        final ext = theme.extension<MemoriesTokens>()!;
        final actual = {
          'verified': ext.verified,
          'copying': ext.copying,
          'pending': ext.pending,
          'error': ext.failed,
        };
        expect(actual.keys.toSet(), status.keys.toSet());
        for (final entry in status.entries) {
          final pair = entry.value as Map<String, dynamic>;
          expect(actual[entry.key]!.surface, hex(pair['surface'] as String));
          expect(
            actual[entry.key]!.onSurface,
            hex(pair['onSurface'] as String),
          );
        }
      });
    });
  }

  group('typography', () {
    final typography = tokens['typography'] as Map<String, dynamic>;
    final styles = typography['styles'] as Map<String, dynamic>;
    final locales = typography['locales'] as Map<String, dynamic>;

    for (final lang in ['ar', 'en']) {
      test('$lang TextTheme equals typography.styles', () {
        final text = ThemeManager.light(lang).textTheme;
        final actual = <String, TextStyle?>{
          'headlineSmall': text.headlineSmall,
          'titleMedium': text.titleMedium,
          'bodyLarge': text.bodyLarge,
          'bodySmall': text.bodySmall,
          'labelLarge': text.labelLarge,
          'displaySmall': text.displaySmall,
        };
        expect(actual.keys.toSet(), styles.keys.toSet());
        final locale = locales[lang] as Map<String, dynamic>;
        for (final entry in styles.entries) {
          final style = entry.value as Map<String, dynamic>;
          final got = actual[entry.key]!;
          expect(got.fontSize, (style['fontSize'] as num).toDouble());
          expect(got.fontWeight!.value, style['fontWeight']);
          expect(got.height, (style['height'][lang] as num).toDouble());
          expect(got.letterSpacing, (style['letterSpacing'] as num).toDouble());
          expect(got.fontFamily, locale['fontFamily']);
          expect(got.fontFamilyFallback, locale['fontFamilyFallback']);
        }
      });
    }
  });

  test('spacing, radii, iconography, layout and brand icon', () {
    final spacing = tokens['spacing'] as Map<String, dynamic>;
    expect(DesignTokens.spacingScale, spacing['scale']);
    expect(DesignTokens.pageMobile, spacing['pageMobile']);
    expect(DesignTokens.pageDesktop, spacing['pageDesktop']);
    expect(DesignTokens.cardPadding, spacing['cardPadding']);
    expect(DesignTokens.sectionGap, spacing['sectionGap']);
    expect(DesignTokens.contentGap, spacing['contentGap']);
    expect(DesignTokens.iconLabelGap, spacing['iconLabelGap']);

    final radii = tokens['radii'] as Map<String, dynamic>;
    expect(DesignTokens.radiusCard, radii['card']);
    expect(DesignTokens.radiusButton, radii['button']);
    expect(DesignTokens.radiusInput, radii['input']);
    expect(DesignTokens.radiusStatusChip, radii['statusChip']);

    final icons = tokens['iconography'] as Map<String, dynamic>;
    expect(DesignTokens.iconStatus, icons['sizes']['status']);
    expect(DesignTokens.iconRegular, icons['sizes']['regular']);
    expect(DesignTokens.iconStrokeWidth, icons['strokeWidth']);

    final layout = tokens['layout'] as Map<String, dynamic>;
    expect(DesignTokens.contentMaxWidth, layout['contentMaxWidth']);
    expect(DesignTokens.twoColumnBreakpoint, layout['twoColumnBreakpoint']);
    expect(DesignTokens.targetMinSize, layout['targetMinSize']);
    expect(DesignTokens.focusStrokeWidth, layout['focusStrokeWidth']);

    final brand = tokens['brandIcon'] as Map<String, dynamic>;
    expect(
      DesignTokens.brandIconBackground,
      hex(brand['background'] as String),
    );
    expect(DesignTokens.brandIconFrontCard, hex(brand['frontCard'] as String));
    expect(DesignTokens.brandIconRearCard, hex(brand['rearCard'] as String));

    final ext = ThemeManager.light('ar').extension<MemoriesTokens>()!;
    expect(ext.pagePadding, spacing['pageMobile']);
    expect(ext.cardPadding, spacing['cardPadding']);
    expect(ext.radiusCard, radii['card']);
    expect(ext.iconStatus, icons['sizes']['status']);
    expect(ext.targetMinSize, layout['targetMinSize']);
  });

  test('material 3 as the tokens ask', () {
    expect(tokens['flutter']['useMaterial3'], isTrue);
    expect(ThemeManager.light('en').useMaterial3, isTrue);
  });
}
