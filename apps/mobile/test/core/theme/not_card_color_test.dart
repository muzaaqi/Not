import 'dart:math' as math;

import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:not_mobile/core/theme/theme.dart';

double _relativeLuminance(Color color) {
  double linearize(double channel) {
    return channel <= 0.03928
        ? channel / 12.92
        : math.pow((channel + 0.055) / 1.055, 2.4).toDouble();
  }

  final red = linearize(color.r);
  final green = linearize(color.g);
  final blue = linearize(color.b);
  return 0.2126 * red + 0.7152 * green + 0.0722 * blue;
}

Color _alphaComposite(Color foreground, Color background) {
  return Color.alphaBlend(foreground, background);
}

double _contrastRatio(Color first, Color second) {
  final firstLuminance = _relativeLuminance(first);
  final secondLuminance = _relativeLuminance(second);
  final lighter = math.max(firstLuminance, secondLuminance);
  final darker = math.min(firstLuminance, secondLuminance);
  return (lighter + 0.05) / (darker + 0.05);
}

void main() {
  group('NotCardColor', () {
    test(
      'parses valid wire values and rejects null, teal, and unknown values',
      () {
        for (final color in NotCardColor.values) {
          expect(NotCardColor.fromWire(color.wireValue), color);
        }
        expect(NotCardColor.fromWire(null), isNull);
        expect(NotCardColor.fromWire('teal'), isNull);
        expect(NotCardColor.fromWire('#ff0000'), isNull);
        expect(NotCardColor.fromWire(''), isNull);
      },
    );

    testWidgets(
      'returns null triple for null and >= 4.5:1 pairs for foreground and mutedForeground in Light and Dark',
      (tester) async {
        for (final theme in [NotTheme.light(), NotTheme.dark()]) {
          late BuildContext capturedContext;
          await tester.pumpWidget(
            MaterialApp(
              theme: theme,
              home: Builder(
                builder: (context) {
                  capturedContext = context;
                  return const SizedBox.shrink();
                },
              ),
            ),
          );

          final neutral = resolveCardColors(capturedContext, null);
          expect(neutral.background, isNull);
          expect(neutral.foreground, isNull);
          expect(neutral.mutedForeground, isNull);

          for (final color in NotCardColor.values) {
            final pair = resolveCardColors(capturedContext, color);
            expect(pair.background, isNotNull);
            expect(pair.foreground, isNotNull);
            expect(pair.mutedForeground, isNotNull);
            expect(
              _contrastRatio(pair.foreground!, pair.background!),
              greaterThanOrEqualTo(4.5),
              reason:
                  'Foreground contrast failed for ${color.wireValue} in ${theme.brightness.name}',
            );
            final compositedMuted = _alphaComposite(
              pair.mutedForeground!,
              pair.background!,
            );
            expect(
              _contrastRatio(compositedMuted, pair.background!),
              greaterThanOrEqualTo(4.5),
              reason:
                  'Muted foreground contrast failed for ${color.wireValue} in ${theme.brightness.name}',
            );
          }
        }
      },
    );
  });
}
