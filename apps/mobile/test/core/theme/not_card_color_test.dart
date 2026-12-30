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

  final r = linearize(color.r);
  final g = linearize(color.g);
  final b = linearize(color.b);
  return 0.2126 * r + 0.7152 * g + 0.0722 * b;
}

double _contrastRatio(Color a, Color b) {
  final lumA = _relativeLuminance(a);
  final lumB = _relativeLuminance(b);
  final lighter = math.max(lumA, lumB);
  final darker = math.min(lumA, lumB);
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
      'returns null triple for null and >= 4.5:1 pairs for all presets in Light and Dark',
      (tester) async {
        for (final theme in [NotTheme.light(), NotTheme.dark()]) {
          late BuildContext captured;
          await tester.pumpWidget(
            MaterialApp(
              theme: theme,
              home: Builder(
                builder: (context) {
                  captured = context;
                  return const SizedBox.shrink();
                },
              ),
            ),
          );

          final neutral = resolveCardColors(captured, null);
          expect(neutral.background, isNull);
          expect(neutral.foreground, isNull);
          expect(neutral.mutedForeground, isNull);

          for (final color in NotCardColor.values) {
            final pair = resolveCardColors(captured, color);
            expect(pair.background, isNotNull);
            expect(pair.foreground, isNotNull);
            expect(pair.mutedForeground, isNotNull);
            expect(
              _contrastRatio(pair.foreground!, pair.background!),
              greaterThanOrEqualTo(4.5),
              reason:
                  'Foreground contrast failed for ${color.wireValue} in ${theme.brightness.name}',
            );
          }
        }
      },
    );
  });
}
