import 'package:material_ui/material_ui.dart';

import 'not_theme.dart';

enum NotCardColor {
  slate('slate'),
  lavender('lavender'),
  sky('sky'),
  sage('sage'),
  amber('amber'),
  rose('rose');

  const NotCardColor(this.wireValue);

  final String wireValue;

  static NotCardColor? fromWire(String? raw) {
    if (raw == null) {
      return null;
    }
    return switch (raw) {
      'slate' => NotCardColor.slate,
      'lavender' => NotCardColor.lavender,
      'sky' => NotCardColor.sky,
      'sage' => NotCardColor.sage,
      'amber' => NotCardColor.amber,
      'rose' => NotCardColor.rose,
      _ => null,
    };
  }
}

typedef ResolvedCardColors = ({
  Color? background,
  Color? foreground,
  Color? mutedForeground,
});

ResolvedCardColors resolveCardColors(
  BuildContext context,
  NotCardColor? color,
) {
  if (color == null) {
    return (background: null, foreground: null, mutedForeground: null);
  }
  final notColors = context.notColors;
  final (background, foreground) = switch (color) {
    NotCardColor.slate => (notColors.tile1, notColors.tileForeground),
    NotCardColor.lavender => (notColors.tile2, notColors.tileForeground),
    NotCardColor.sky => (notColors.tile3, notColors.tileForeground),
    NotCardColor.sage => (
      notColors.successSoft,
      notColors.successSoftForeground,
    ),
    NotCardColor.amber => (
      notColors.warningSoft,
      notColors.warningSoftForeground,
    ),
    NotCardColor.rose => (notColors.roseSoft, notColors.roseSoftForeground),
  };
  return (
    background: background,
    foreground: foreground,
    mutedForeground: foreground.withValues(alpha: 0.78),
  );
}
