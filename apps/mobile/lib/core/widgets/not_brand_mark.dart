import 'package:material_ui/material_ui.dart';

import '../theme/theme.dart';

class NotBrandMark extends StatelessWidget {
  const NotBrandMark({
    super.key,
    this.size = 48,
    this.withBackground = false,
    this.semanticLabel,
  });

  final double size;
  final bool withBackground;
  final String? semanticLabel;

  @override
  Widget build(BuildContext context) {
    final scheme = context.colorScheme;
    final notColors = context.notColors;
    final isDark = scheme.brightness == Brightness.dark;

    final backgroundColor = withBackground ? scheme.primary : null;
    final pillarColor = withBackground ? scheme.onPrimary : scheme.primary;
    final ribbonColor = withBackground
        ? (isDark ? scheme.primaryContainer : notColors.primarySoft).withValues(
            alpha: 0.88,
          )
        : (isDark
                  ? Color.lerp(scheme.primary, scheme.inversePrimary, 0.45)!
                  : scheme.primary)
              .withValues(alpha: isDark ? 0.88 : 0.72);

    final paint = CustomPaint(
      size: Size.square(size),
      painter: _RibbonFoldPainter(
        backgroundColor: backgroundColor,
        pillarColor: pillarColor,
        ribbonColor: ribbonColor,
      ),
    );

    if (semanticLabel == null) {
      return ExcludeSemantics(child: paint);
    }

    return Semantics(image: true, label: semanticLabel, child: paint);
  }
}

class _RibbonFoldPainter extends CustomPainter {
  const _RibbonFoldPainter({
    required this.backgroundColor,
    required this.pillarColor,
    required this.ribbonColor,
  });

  final Color? backgroundColor;
  final Color pillarColor;
  final Color ribbonColor;

  static const double _viewBox = 1024;

  @override
  void paint(Canvas canvas, Size size) {
    final scale = size.width / _viewBox;
    canvas.save();
    canvas.scale(scale, size.height / _viewBox);

    if (backgroundColor != null) {
      final bgPaint = Paint()..color = backgroundColor!;
      canvas.drawRRect(
        RRect.fromRectAndRadius(
          const Rect.fromLTWH(0, 0, _viewBox, _viewBox),
          const Radius.circular(224),
        ),
        bgPaint,
      );
    }

    final pillarPaint = Paint()..color = pillarColor;
    canvas.drawRRect(
      RRect.fromRectAndRadius(
        const Rect.fromLTWH(256, 248, 126, 528),
        const Radius.circular(63),
      ),
      pillarPaint,
    );
    canvas.drawRRect(
      RRect.fromRectAndRadius(
        const Rect.fromLTWH(642, 248, 126, 528),
        const Radius.circular(63),
      ),
      pillarPaint,
    );

    final ribbonPath = Path()
      ..moveTo(319, 250)
      ..cubicTo(348, 250, 374, 264, 391, 288)
      ..lineTo(748, 706)
      ..cubicTo(766, 729, 750, 776, 705, 776)
      ..cubicTo(676, 776, 650, 762, 633, 738)
      ..lineTo(276, 320)
      ..cubicTo(258, 297, 274, 250, 319, 250)
      ..close();

    canvas.drawPath(ribbonPath, Paint()..color = ribbonColor);
    canvas.restore();
  }

  @override
  bool shouldRepaint(covariant _RibbonFoldPainter oldDelegate) {
    return oldDelegate.backgroundColor != backgroundColor ||
        oldDelegate.pillarColor != pillarColor ||
        oldDelegate.ribbonColor != ribbonColor;
  }
}
