import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:material_ui/material_ui.dart';

import '../../../core/strings/app_strings.dart';
import '../../../core/theme/theme.dart';

enum MarkdownCalloutType { note, tip, important, warning, caution }

MarkdownCalloutType? parseMarkdownCalloutType(String rawMarker) {
  return switch (rawMarker.trim().toUpperCase()) {
    'NOTE' => MarkdownCalloutType.note,
    'TIP' => MarkdownCalloutType.tip,
    'IMPORTANT' => MarkdownCalloutType.important,
    'WARNING' => MarkdownCalloutType.warning,
    'CAUTION' => MarkdownCalloutType.caution,
    _ => null,
  };
}

class MarkdownCalloutCard extends StatelessWidget {
  const MarkdownCalloutCard({
    super.key,
    required this.type,
    required this.body,
  });

  final MarkdownCalloutType type;
  final String body;

  @override
  Widget build(BuildContext context) {
    final scheme = context.colorScheme;
    final notColors = context.notColors;
    final textTheme = context.textTheme;

    final (background, accent, icon, label) = switch (type) {
      MarkdownCalloutType.note => (
        notColors.primarySoft,
        notColors.primarySoftForeground,
        LucideIcons.info,
        AppStrings.calloutNoteLabel,
      ),
      MarkdownCalloutType.tip => (
        notColors.successSoft,
        notColors.successSoftForeground,
        LucideIcons.lightbulb,
        AppStrings.calloutTipLabel,
      ),
      MarkdownCalloutType.important => (
        notColors.agentSoft,
        notColors.agentSoftForeground,
        LucideIcons.badgeAlert,
        AppStrings.calloutImportantLabel,
      ),
      MarkdownCalloutType.warning => (
        notColors.warningSoft,
        notColors.warningSoftForeground,
        LucideIcons.triangleAlert,
        AppStrings.calloutWarningLabel,
      ),
      MarkdownCalloutType.caution => (
        scheme.errorContainer,
        scheme.onErrorContainer,
        LucideIcons.octagonAlert,
        AppStrings.calloutCautionLabel,
      ),
    };

    return Container(
      width: double.infinity,
      margin: const EdgeInsets.symmetric(vertical: NotSpacing.xs),
      padding: const EdgeInsets.all(NotSpacing.md),
      decoration: BoxDecoration(
        color: background,
        borderRadius: BorderRadius.circular(NotRadius.lg),
        border: Border(
          left: BorderSide(color: accent, width: NotBorder.focusWidth),
        ),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        mainAxisSize: MainAxisSize.min,
        children: [
          Row(
            children: [
              Icon(icon, size: NotIconSize.sm, color: accent),
              const SizedBox(width: NotSpacing.xs),
              Text(label, style: textTheme.labelLarge?.copyWith(color: accent)),
            ],
          ),
          if (body.trim().isNotEmpty) ...[
            const SizedBox(height: NotSpacing.xs),
            Text(
              body.trim(),
              style: textTheme.bodyMedium?.copyWith(color: scheme.onSurface),
            ),
          ],
        ],
      ),
    );
  }
}
