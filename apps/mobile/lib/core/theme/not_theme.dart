import 'package:material_ui/material_ui.dart';

import 'not_colors.dart';
import 'not_tokens.dart';
import 'not_typography.dart';

abstract final class NotTheme {
  static ThemeData light() {
    return _build(
      scheme: NotColors.lightColorScheme,
      extension: NotColors.light,
    );
  }

  static ThemeData dark() {
    return _build(scheme: NotColors.darkColorScheme, extension: NotColors.dark);
  }

  static ThemeData _build({
    required ColorScheme scheme,
    required NotColors extension,
  }) {
    final textTheme = NotTypography.buildTextTheme(scheme);

    return ThemeData(
      useMaterial3: true,
      brightness: scheme.brightness,
      colorScheme: scheme,
      scaffoldBackgroundColor: scheme.surface,
      fontFamily: NotTypography.bodyFamily,
      textTheme: textTheme,
      extensions: <ThemeExtension<dynamic>>[extension],
      cardTheme: CardThemeData(
        color: scheme.surfaceContainerLow,
        elevation: 0,
        margin: EdgeInsets.zero,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(NotRadius.xl4),
          side: BorderSide(
            color: NotBorder.ringColor(scheme),
            width: NotBorder.width,
          ),
        ),
      ),
      dividerTheme: DividerThemeData(
        color: scheme.outlineVariant,
        thickness: NotBorder.width,
        space: NotBorder.width,
      ),
      snackBarTheme: SnackBarThemeData(
        behavior: SnackBarBehavior.floating,
        backgroundColor: scheme.inverseSurface,
        contentTextStyle: textTheme.bodyMedium?.copyWith(
          color: scheme.onInverseSurface,
        ),
        actionTextColor: scheme.inversePrimary,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(NotRadius.xl2),
        ),
      ),
      appBarTheme: AppBarTheme(
        backgroundColor: scheme.surface,
        foregroundColor: scheme.onSurface,
        elevation: 0,
        scrolledUnderElevation: 0,
        centerTitle: false,
        titleTextStyle: textTheme.headlineMedium,
      ),
    );
  }
}

extension NotThemeContext on BuildContext {
  ColorScheme get colorScheme => Theme.of(this).colorScheme;
  TextTheme get textTheme => Theme.of(this).textTheme;
  NotColors get notColors {
    final extension = Theme.of(this).extension<NotColors>();
    if (extension != null) {
      return extension;
    }
    return Theme.of(this).brightness == Brightness.dark
        ? NotColors.dark
        : NotColors.light;
  }
}
