import 'package:material_ui/material_ui.dart';

abstract final class NotTypography {
  static const String headingFamily = 'PlusJakartaSans';
  static const String bodyFamily = 'PlusJakartaSans';
  static const String monoFamily = 'JetBrainsMono';

  static TextStyle monoStyle(
    TextStyle? base, {
    bool enableLigatures = true,
    Color? color,
    Color? backgroundColor,
  }) {
    final featureState = enableLigatures
        ? const [FontFeature.enable('liga'), FontFeature.enable('calt')]
        : const [FontFeature.disable('liga'), FontFeature.disable('calt')];
    return (base ?? const TextStyle(fontSize: 13)).copyWith(
      fontFamily: monoFamily,
      fontFeatures: featureState,
      color: color,
      backgroundColor: backgroundColor,
    );
  }

  static TextStyle statNumber(TextTheme textTheme, {Color? color}) {
    return (textTheme.displaySmall ?? const TextStyle(fontSize: 32)).copyWith(
      fontFamily: bodyFamily,
      fontWeight: FontWeight.w700,
      fontFeatures: const [FontFeature.tabularFigures()],
      height: 1.1,
      color: color,
    );
  }

  static TextTheme buildTextTheme(ColorScheme scheme) {
    final foreground = scheme.onSurface;
    final muted = scheme.onSurfaceVariant;

    return TextTheme(
      displaySmall: TextStyle(
        fontFamily: headingFamily,
        fontSize: 32,
        fontWeight: FontWeight.w700,
        height: 1.15,
        letterSpacing: -0.4,
        color: foreground,
      ),
      headlineMedium: TextStyle(
        fontFamily: headingFamily,
        fontSize: 26,
        fontWeight: FontWeight.w700,
        height: 1.2,
        letterSpacing: -0.3,
        color: foreground,
      ),
      headlineSmall: TextStyle(
        fontFamily: headingFamily,
        fontSize: 22,
        fontWeight: FontWeight.w600,
        height: 1.25,
        letterSpacing: -0.2,
        color: foreground,
      ),
      titleLarge: TextStyle(
        fontFamily: headingFamily,
        fontSize: 20,
        fontWeight: FontWeight.w600,
        height: 1.25,
        color: foreground,
      ),
      titleMedium: TextStyle(
        fontFamily: headingFamily,
        fontSize: 17,
        fontWeight: FontWeight.w600,
        height: 1.3,
        color: foreground,
      ),
      titleSmall: TextStyle(
        fontFamily: bodyFamily,
        fontSize: 15,
        fontWeight: FontWeight.w600,
        height: 1.35,
        color: foreground,
      ),
      bodyLarge: TextStyle(
        fontFamily: bodyFamily,
        fontSize: 16,
        fontWeight: FontWeight.w400,
        height: 1.5,
        color: foreground,
      ),
      bodyMedium: TextStyle(
        fontFamily: bodyFamily,
        fontSize: 15,
        fontWeight: FontWeight.w400,
        height: 1.45,
        color: foreground,
      ),
      bodySmall: TextStyle(
        fontFamily: bodyFamily,
        fontSize: 13,
        fontWeight: FontWeight.w400,
        height: 1.4,
        color: muted,
      ),
      labelLarge: TextStyle(
        fontFamily: bodyFamily,
        fontSize: 14,
        fontWeight: FontWeight.w600,
        height: 1.2,
        color: foreground,
      ),
      labelMedium: TextStyle(
        fontFamily: bodyFamily,
        fontSize: 12,
        fontWeight: FontWeight.w600,
        height: 1.2,
        color: foreground,
      ),
      labelSmall: TextStyle(
        fontFamily: bodyFamily,
        fontSize: 11,
        fontWeight: FontWeight.w500,
        height: 1.2,
        color: muted,
      ),
    );
  }
}
