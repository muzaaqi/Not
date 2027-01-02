import 'package:material_ui/material_ui.dart';

import 'not_colors.dart';

enum CodeThemePreset {
  appTheme,
  oneDark,
  githubDark,
  githubLight,
  catppuccinMocha,
  catppuccinLatte,
}

@immutable
class NotCodePalette {
  const NotCodePalette({
    required this.background,
    required this.headerBackground,
    required this.border,
    required this.foreground,
    required this.muted,
    required this.keyword,
    required this.string,
    required this.attribute,
    required this.number,
    required this.type,
    required this.deletion,
  });

  final Color background;
  final Color headerBackground;
  final Color border;
  final Color foreground;
  final Color muted;
  final Color keyword;
  final Color string;
  final Color attribute;
  final Color number;
  final Color type;
  final Color deletion;

  factory NotCodePalette.resolve(
    CodeThemePreset preset, {
    required ColorScheme scheme,
    required NotColors notColors,
  }) {
    return switch (preset) {
      CodeThemePreset.appTheme => NotCodePalette(
        background: scheme.surfaceContainerHighest,
        headerBackground: scheme.surfaceContainerHigh,
        border: scheme.outlineVariant.withValues(alpha: 0.6),
        foreground: scheme.onSurface,
        muted: scheme.onSurfaceVariant,
        keyword: scheme.primary,
        string: notColors.successSoftForeground,
        attribute: notColors.warningSoftForeground,
        number: scheme.secondary,
        type: scheme.tertiary,
        deletion: scheme.error,
      ),
      CodeThemePreset.oneDark => const NotCodePalette(
        background: Color(0xFF282C34),
        headerBackground: Color(0xFF21252B),
        border: Color(0xFF3E4451),
        foreground: Color(0xFFABB2BF),
        muted: Color(0xFF7F848E),
        keyword: Color(0xFFC678DD),
        string: Color(0xFF98C379),
        attribute: Color(0xFFD19A66),
        number: Color(0xFFE5C07B),
        type: Color(0xFF61AFEF),
        deletion: Color(0xFFE06C75),
      ),
      CodeThemePreset.githubDark => const NotCodePalette(
        background: Color(0xFF0D1117),
        headerBackground: Color(0xFF161B22),
        border: Color(0xFF30363D),
        foreground: Color(0xFFC9D1D9),
        muted: Color(0xFF8B949E),
        keyword: Color(0xFFFF7B72),
        string: Color(0xFFA5D6FF),
        attribute: Color(0xFF79C0FF),
        number: Color(0xFF79C0FF),
        type: Color(0xFFD2A8FF),
        deletion: Color(0xFFFFA198),
      ),
      CodeThemePreset.githubLight => const NotCodePalette(
        background: Color(0xFFF6F8FA),
        headerBackground: Color(0xFFEAEEF2),
        border: Color(0xFFD0D7DE),
        foreground: Color(0xFF1F2328),
        muted: Color(0xFF59636E),
        keyword: Color(0xFFCF222E),
        string: Color(0xFF0A3069),
        attribute: Color(0xFF0550AE),
        number: Color(0xFF0550AE),
        type: Color(0xFF8250DF),
        deletion: Color(0xFFA40E26),
      ),
      CodeThemePreset.catppuccinMocha => const NotCodePalette(
        background: Color(0xFF1E1E2E),
        headerBackground: Color(0xFF181825),
        border: Color(0xFF313244),
        foreground: Color(0xFFCDD6F4),
        muted: Color(0xFF7F849C),
        keyword: Color(0xFFCBA6F7),
        string: Color(0xFFA6E3A1),
        attribute: Color(0xFFFAB387),
        number: Color(0xFFF9E2AF),
        type: Color(0xFF89B4FA),
        deletion: Color(0xFFF38BA8),
      ),
      CodeThemePreset.catppuccinLatte => const NotCodePalette(
        background: Color(0xFFEFF1F5),
        headerBackground: Color(0xFFE6E9EF),
        border: Color(0xFFCCD0DA),
        foreground: Color(0xFF4C4F69),
        muted: Color(0xFF6C6F85),
        keyword: Color(0xFF8839EF),
        string: Color(0xFF40A02B),
        attribute: Color(0xFFFE640B),
        number: Color(0xFFDF8E1D),
        type: Color(0xFF1E66F5),
        deletion: Color(0xFFD20F39),
      ),
    };
  }
}
