import 'package:material_ui/material_ui.dart';

abstract final class NotSpacing {
  static const double xxs = 2;
  static const double xs = 4;
  static const double sm = 8;
  static const double md = 12;
  static const double lg = 16;
  static const double xl = 24;
  static const double xxl = 32;
  static const double xxxl = 48;
}

abstract final class NotRadius {
  static const double base = 10;

  static const double sm = base * 0.6;
  static const double md = base * 0.8;
  static const double lg = base;
  static const double xl = base * 1.4;
  static const double xl2 = base * 1.8;
  static const double xl3 = base * 2.2;
  static const double xl4 = base * 2.6;
  static const double full = 999;
}

abstract final class NotIconSize {
  static const double xs = 14;
  static const double sm = 16;
  static const double md = 18;
  static const double lg = 20;
  static const double xl = 24;
  static const double xxl = 40;
}

abstract final class NotSizes {
  static const double minTouchTarget = 48;
  static const double emptyMediaSize = 40;
  static const double floatingNavHeight = 64;
  static const double detachedAddSize = 56;
  static const double floatingNavGap = 10;
  static const double progressBarHeight = 12;
  static const double sheetHandleWidth = 36;
  static const double sheetHandleHeight = 4;
}

abstract final class NotBorder {
  static const double width = 1;
  static const double focusWidth = 2;

  static Color ringColor(ColorScheme scheme) {
    final alpha = scheme.brightness == Brightness.dark ? 0.10 : 0.05;
    return scheme.onSurface.withValues(alpha: alpha);
  }

  static Color inputFill(ColorScheme scheme) {
    return scheme.surfaceContainerHighest.withValues(alpha: 0.50);
  }
}

abstract final class NotShadows {
  static List<BoxShadow> card(ColorScheme scheme) {
    final alpha = scheme.brightness == Brightness.dark ? 0.24 : 0.06;
    return [
      BoxShadow(
        color: scheme.shadow.withValues(alpha: alpha),
        blurRadius: 12,
        offset: const Offset(0, 4),
      ),
    ];
  }

  static List<BoxShadow> floating(ColorScheme scheme) {
    return [
      BoxShadow(
        color: scheme.shadow.withValues(alpha: 0.12),
        blurRadius: 18,
        offset: const Offset(0, 6),
      ),
    ];
  }

  static List<BoxShadow> sheet(ColorScheme scheme) {
    return [
      BoxShadow(
        color: scheme.shadow.withValues(alpha: 0.14),
        blurRadius: 24,
        offset: const Offset(0, -4),
      ),
    ];
  }
}

abstract final class NotDuration {
  static const Duration fast = Duration(milliseconds: 150);
  static const Duration normal = Duration(milliseconds: 220);
  static const Duration toast = Duration(seconds: 5);
}

abstract final class NotCurves {
  static const Curve standard = Curves.easeOut;
}
