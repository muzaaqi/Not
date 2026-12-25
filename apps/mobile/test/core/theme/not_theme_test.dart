import 'dart:math' as math;

import 'package:material_ui/material_ui.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:not_mobile/core/theme/theme.dart';

double _linearizeChannel(double channel) {
  return channel <= 0.03928
      ? channel / 12.92
      : math.pow((channel + 0.055) / 1.055, 2.4).toDouble();
}

double _relativeLuminance(Color color) {
  final red = _linearizeChannel(color.r);
  final green = _linearizeChannel(color.g);
  final blue = _linearizeChannel(color.b);
  return 0.2126 * red + 0.7152 * green + 0.0722 * blue;
}

double _contrastRatio(Color foreground, Color background) {
  final first = _relativeLuminance(foreground);
  final second = _relativeLuminance(background);
  final lighter = math.max(first, second);
  final darker = math.min(first, second);
  return (lighter + 0.05) / (darker + 0.05);
}

void main() {
  group('NotTheme', () {
    test('attaches NotColors and exact DESIGN.md brand and agent colors', () {
      final light = NotTheme.light();
      final dark = NotTheme.dark();

      expect(light.colorScheme.primary, const Color(0xFF3A5A8C));
      expect(dark.colorScheme.primary, const Color(0xFFC8D3EA));

      final lightExtension = light.extension<NotColors>();
      final darkExtension = dark.extension<NotColors>();

      expect(lightExtension, isNotNull);
      expect(darkExtension, isNotNull);
      expect(lightExtension!.agent, const Color(0xFF207070));
      expect(darkExtension!.agent, const Color(0xFF65D2D2));
    });

    test('uses PlusJakartaSans for headings and body copy', () {
      final light = NotTheme.light();
      final dark = NotTheme.dark();

      expect(light.textTheme.headlineMedium?.fontFamily, 'PlusJakartaSans');
      expect(light.textTheme.titleLarge?.fontFamily, 'PlusJakartaSans');
      expect(light.textTheme.bodyMedium?.fontFamily, 'PlusJakartaSans');
      expect(light.textTheme.labelMedium?.fontFamily, 'PlusJakartaSans');

      expect(dark.textTheme.headlineMedium?.fontFamily, 'PlusJakartaSans');
      expect(dark.textTheme.bodyMedium?.fontFamily, 'PlusJakartaSans');
    });

    test('NotColors.lerp interpolates cleanly between light and dark', () {
      final mid = NotColors.light.lerp(NotColors.dark, 0.5);
      expect(mid.primarySoft, isNot(equals(NotColors.light.primarySoft)));
      expect(mid.primarySoft, isNot(equals(NotColors.dark.primarySoft)));
      expect(mid.agent, isNot(equals(NotColors.light.agent)));
    });

    test('all key Light text pairs meet WCAG AA contrast >= 4.5:1', () {
      final scheme = NotTheme.light().colorScheme;
      final ext = NotColors.light;

      final pairs = <String, (Color, Color)>{
        'onSurface on surface': (scheme.onSurface, scheme.surface),
        'onSurfaceVariant on surface': (
          scheme.onSurfaceVariant,
          scheme.surface,
        ),
        'onPrimary on primary': (scheme.onPrimary, scheme.primary),
        'onSecondaryContainer on secondaryContainer': (
          scheme.onSecondaryContainer,
          scheme.secondaryContainer,
        ),
        'onPrimaryContainer on primaryContainer': (
          scheme.onPrimaryContainer,
          scheme.primaryContainer,
        ),
        'primarySoftForeground on primarySoft': (
          ext.primarySoftForeground,
          ext.primarySoft,
        ),
        'tileForeground on tile1': (ext.tileForeground, ext.tile1),
        'tileForeground on tile2': (ext.tileForeground, ext.tile2),
        'tileForeground on tile3': (ext.tileForeground, ext.tile3),
        'successForeground on success': (ext.successForeground, ext.success),
        'successSoftForeground on successSoft': (
          ext.successSoftForeground,
          ext.successSoft,
        ),
        'warningForeground on warning': (ext.warningForeground, ext.warning),
        'warningSoftForeground on warningSoft': (
          ext.warningSoftForeground,
          ext.warningSoft,
        ),
        'agentForeground on agent': (ext.agentForeground, ext.agent),
        'agentSoftForeground on agentSoft': (
          ext.agentSoftForeground,
          ext.agentSoft,
        ),
        'onError on error': (scheme.onError, scheme.error),
      };

      for (final entry in pairs.entries) {
        final ratio = _contrastRatio(entry.value.$1, entry.value.$2);
        expect(
          ratio,
          greaterThanOrEqualTo(4.5),
          reason: '${entry.key} contrast was ${ratio.toStringAsFixed(2)}',
        );
      }
    });

    test('all key Dark text pairs meet WCAG AA contrast >= 4.5:1', () {
      final scheme = NotTheme.dark().colorScheme;
      final ext = NotColors.dark;

      final pairs = <String, (Color, Color)>{
        'onSurface on surface': (scheme.onSurface, scheme.surface),
        'onSurfaceVariant on surface': (
          scheme.onSurfaceVariant,
          scheme.surface,
        ),
        'onPrimary on primary': (scheme.onPrimary, scheme.primary),
        'onSecondaryContainer on secondaryContainer': (
          scheme.onSecondaryContainer,
          scheme.secondaryContainer,
        ),
        'onPrimaryContainer on primaryContainer': (
          scheme.onPrimaryContainer,
          scheme.primaryContainer,
        ),
        'primarySoftForeground on primarySoft': (
          ext.primarySoftForeground,
          ext.primarySoft,
        ),
        'tileForeground on tile1': (ext.tileForeground, ext.tile1),
        'tileForeground on tile2': (ext.tileForeground, ext.tile2),
        'tileForeground on tile3': (ext.tileForeground, ext.tile3),
        'successForeground on success': (ext.successForeground, ext.success),
        'successSoftForeground on successSoft': (
          ext.successSoftForeground,
          ext.successSoft,
        ),
        'warningForeground on warning': (ext.warningForeground, ext.warning),
        'warningSoftForeground on warningSoft': (
          ext.warningSoftForeground,
          ext.warningSoft,
        ),
        'agentForeground on agent': (ext.agentForeground, ext.agent),
        'agentSoftForeground on agentSoft': (
          ext.agentSoftForeground,
          ext.agentSoft,
        ),
        'onError on error': (scheme.onError, scheme.error),
      };

      for (final entry in pairs.entries) {
        final ratio = _contrastRatio(entry.value.$1, entry.value.$2);
        expect(
          ratio,
          greaterThanOrEqualTo(4.5),
          reason: '${entry.key} contrast was ${ratio.toStringAsFixed(2)}',
        );
      }
    });
  });
}
