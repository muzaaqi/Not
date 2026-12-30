import 'package:material_ui/material_ui.dart';

@immutable
class NotColors extends ThemeExtension<NotColors> {
  const NotColors({
    required this.primarySoft,
    required this.primarySoftForeground,
    required this.tile1,
    required this.tile2,
    required this.tile3,
    required this.tileForeground,
    required this.success,
    required this.successForeground,
    required this.successSoft,
    required this.successSoftForeground,
    required this.warning,
    required this.warningForeground,
    required this.warningSoft,
    required this.warningSoftForeground,
    required this.roseSoft,
    required this.roseSoftForeground,
    required this.agent,
    required this.agentForeground,
    required this.agentSoft,
    required this.agentSoftForeground,
  });

  final Color primarySoft;
  final Color primarySoftForeground;
  final Color tile1;
  final Color tile2;
  final Color tile3;
  final Color tileForeground;
  final Color success;
  final Color successForeground;
  final Color successSoft;
  final Color successSoftForeground;
  final Color warning;
  final Color warningForeground;
  final Color warningSoft;
  final Color warningSoftForeground;
  final Color roseSoft;
  final Color roseSoftForeground;
  final Color agent;
  final Color agentForeground;
  final Color agentSoft;
  final Color agentSoftForeground;

  static const NotColors light = NotColors(
    primarySoft: Color(0xFFC8D3EA),
    primarySoftForeground: Color(0xFF162235),
    tile1: Color(0xFFC8D3EA),
    tile2: Color(0xFFD6CEE7),
    tile3: Color(0xFFBDD8E5),
    tileForeground: Color(0xFF0E141D),
    success: Color(0xFF0B7643),
    successForeground: Color(0xFFFCFCFC),
    successSoft: Color(0xFFCFF2DA),
    successSoftForeground: Color(0xFF0A4728),
    warning: Color(0xFF8C5D2B),
    warningForeground: Color(0xFFFCFCFC),
    warningSoft: Color(0xFFFEE9BE),
    warningSoftForeground: Color(0xFF5D3A14),
    roseSoft: Color(0xFFF6D5DA),
    roseSoftForeground: Color(0xFF5B1F2A),
    agent: Color(0xFF207070),
    agentForeground: Color(0xFFFCFCFC),
    agentSoft: Color(0xFFCAF1F0),
    agentSoftForeground: Color(0xFF144242),
  );

  static const NotColors dark = NotColors(
    primarySoft: Color(0xFF232D45),
    primarySoftForeground: Color(0xFFE1E8F6),
    tile1: Color(0xFF232D45),
    tile2: Color(0xFF312941),
    tile3: Color(0xFF123240),
    tileForeground: Color(0xFFF0F2F5),
    success: Color(0xFF6CD092),
    successForeground: Color(0xFF0B1C12),
    successSoft: Color(0xFF0F3620),
    successSoftForeground: Color(0xFFC0F0CF),
    warning: Color(0xFFF0BA59),
    warningForeground: Color(0xFF241806),
    warningSoft: Color(0xFF442E09),
    warningSoftForeground: Color(0xFFFBE0A6),
    roseSoft: Color(0xFF432229),
    roseSoftForeground: Color(0xFFF9D5DB),
    agent: Color(0xFF65D2D2),
    agentForeground: Color(0xFF071A1A),
    agentSoft: Color(0xFF023536),
    agentSoftForeground: Color(0xFFC4ECEC),
  );

  static const ColorScheme lightColorScheme = ColorScheme(
    brightness: Brightness.light,
    primary: Color(0xFF3A5A8C),
    onPrimary: Color(0xFFFCFCFC),
    primaryContainer: Color(0xFFE5EBF8),
    onPrimaryContainer: Color(0xFF21314A),
    secondary: Color(0xFF3A5A8C),
    onSecondary: Color(0xFFFCFCFC),
    secondaryContainer: Color(0xFFEFF3F8),
    onSecondaryContainer: Color(0xFF21314A),
    tertiary: Color(0xFF207070),
    onTertiary: Color(0xFFFCFCFC),
    tertiaryContainer: Color(0xFFCAF1F0),
    onTertiaryContainer: Color(0xFF144242),
    error: Color(0xFFC9302D),
    onError: Color(0xFFFCFCFC),
    errorContainer: Color(0xFFFDE4E3),
    onErrorContainer: Color(0xFF691513),
    surface: Color(0xFFF8FAFD),
    onSurface: Color(0xFF0E141D),
    onSurfaceVariant: Color(0xFF5B6472),
    surfaceContainerLowest: Color(0xFFFFFFFF),
    surfaceContainerLow: Color(0xFFFFFFFF),
    surfaceContainer: Color(0xFFF3F6FA),
    surfaceContainerHigh: Color(0xFFFFFFFF),
    surfaceContainerHighest: Color(0xFFEFF3F8),
    outline: Color(0xFFDFE3EA),
    outlineVariant: Color(0xFFDFE3EA),
    shadow: Color(0xFF0E141D),
    scrim: Color(0xFF0E141D),
    inverseSurface: Color(0xFF141B26),
    onInverseSurface: Color(0xFFF0F2F5),
    inversePrimary: Color(0xFFC8D3EA),
  );

  static const ColorScheme darkColorScheme = ColorScheme(
    brightness: Brightness.dark,
    primary: Color(0xFFC8D3EA),
    onPrimary: Color(0xFF11161F),
    primaryContainer: Color(0xFF232E42),
    onPrimaryContainer: Color(0xFFF0F2F5),
    secondary: Color(0xFFC8D3EA),
    onSecondary: Color(0xFF11161F),
    secondaryContainer: Color(0xFF1E2735),
    onSecondaryContainer: Color(0xFFF0F2F5),
    tertiary: Color(0xFF65D2D2),
    onTertiary: Color(0xFF071A1A),
    tertiaryContainer: Color(0xFF023536),
    onTertiaryContainer: Color(0xFFC4ECEC),
    error: Color(0xFFEF6567),
    onError: Color(0xFF230E0E),
    errorContainer: Color(0xFF471B1C),
    onErrorContainer: Color(0xFFFCD8D8),
    surface: Color(0xFF0A1018),
    onSurface: Color(0xFFF0F2F5),
    onSurfaceVariant: Color(0xFF9AA5B8),
    surfaceContainerLowest: Color(0xFF0A1018),
    surfaceContainerLow: Color(0xFF141B26),
    surfaceContainer: Color(0xFF161F2B),
    surfaceContainerHigh: Color(0xFF19222F),
    surfaceContainerHighest: Color(0xFF1E2735),
    outline: Color(0xFF333E50),
    outlineVariant: Color(0xFF2A3342),
    shadow: Color(0xFF000000),
    scrim: Color(0xFF000000),
    inverseSurface: Color(0xFFF0F2F5),
    onInverseSurface: Color(0xFF0E141D),
    inversePrimary: Color(0xFF3A5A8C),
  );

  @override
  NotColors copyWith({
    Color? primarySoft,
    Color? primarySoftForeground,
    Color? tile1,
    Color? tile2,
    Color? tile3,
    Color? tileForeground,
    Color? success,
    Color? successForeground,
    Color? successSoft,
    Color? successSoftForeground,
    Color? warning,
    Color? warningForeground,
    Color? warningSoft,
    Color? warningSoftForeground,
    Color? roseSoft,
    Color? roseSoftForeground,
    Color? agent,
    Color? agentForeground,
    Color? agentSoft,
    Color? agentSoftForeground,
  }) {
    return NotColors(
      primarySoft: primarySoft ?? this.primarySoft,
      primarySoftForeground:
          primarySoftForeground ?? this.primarySoftForeground,
      tile1: tile1 ?? this.tile1,
      tile2: tile2 ?? this.tile2,
      tile3: tile3 ?? this.tile3,
      tileForeground: tileForeground ?? this.tileForeground,
      success: success ?? this.success,
      successForeground: successForeground ?? this.successForeground,
      successSoft: successSoft ?? this.successSoft,
      successSoftForeground:
          successSoftForeground ?? this.successSoftForeground,
      warning: warning ?? this.warning,
      warningForeground: warningForeground ?? this.warningForeground,
      warningSoft: warningSoft ?? this.warningSoft,
      warningSoftForeground:
          warningSoftForeground ?? this.warningSoftForeground,
      roseSoft: roseSoft ?? this.roseSoft,
      roseSoftForeground: roseSoftForeground ?? this.roseSoftForeground,
      agent: agent ?? this.agent,
      agentForeground: agentForeground ?? this.agentForeground,
      agentSoft: agentSoft ?? this.agentSoft,
      agentSoftForeground: agentSoftForeground ?? this.agentSoftForeground,
    );
  }

  @override
  NotColors lerp(ThemeExtension<NotColors>? other, double t) {
    if (other is! NotColors) {
      return this;
    }
    return NotColors(
      primarySoft: Color.lerp(primarySoft, other.primarySoft, t)!,
      primarySoftForeground: Color.lerp(
        primarySoftForeground,
        other.primarySoftForeground,
        t,
      )!,
      tile1: Color.lerp(tile1, other.tile1, t)!,
      tile2: Color.lerp(tile2, other.tile2, t)!,
      tile3: Color.lerp(tile3, other.tile3, t)!,
      tileForeground: Color.lerp(tileForeground, other.tileForeground, t)!,
      success: Color.lerp(success, other.success, t)!,
      successForeground: Color.lerp(
        successForeground,
        other.successForeground,
        t,
      )!,
      successSoft: Color.lerp(successSoft, other.successSoft, t)!,
      successSoftForeground: Color.lerp(
        successSoftForeground,
        other.successSoftForeground,
        t,
      )!,
      warning: Color.lerp(warning, other.warning, t)!,
      warningForeground: Color.lerp(
        warningForeground,
        other.warningForeground,
        t,
      )!,
      warningSoft: Color.lerp(warningSoft, other.warningSoft, t)!,
      warningSoftForeground: Color.lerp(
        warningSoftForeground,
        other.warningSoftForeground,
        t,
      )!,
      roseSoft: Color.lerp(roseSoft, other.roseSoft, t)!,
      roseSoftForeground: Color.lerp(
        roseSoftForeground,
        other.roseSoftForeground,
        t,
      )!,
      agent: Color.lerp(agent, other.agent, t)!,
      agentForeground: Color.lerp(agentForeground, other.agentForeground, t)!,
      agentSoft: Color.lerp(agentSoft, other.agentSoft, t)!,
      agentSoftForeground: Color.lerp(
        agentSoftForeground,
        other.agentSoftForeground,
        t,
      )!,
    );
  }
}
