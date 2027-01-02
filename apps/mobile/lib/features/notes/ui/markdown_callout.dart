import 'package:flutter_markdown_plus/flutter_markdown_plus.dart';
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
    this.enableLigatures = true,
  });

  final MarkdownCalloutType type;
  final String body;
  final bool enableLigatures;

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

    final bodyStyle = textTheme.bodyMedium?.copyWith(color: scheme.onSurface);
    final codeStyle = NotTypography.monoStyle(
      textTheme.bodySmall,
      enableLigatures: enableLigatures,
      color: scheme.onSurface,
      backgroundColor: scheme.surfaceContainerHighest.withValues(alpha: 0.7),
    );

    return Container(
      margin: const EdgeInsets.symmetric(vertical: NotSpacing.xs),
      child: ClipRRect(
        borderRadius: BorderRadius.circular(NotRadius.lg),
        child: Container(
          width: double.infinity,
          color: background,
          child: Stack(
            children: [
              Positioned(
                left: 0,
                top: 0,
                bottom: 0,
                child: Container(width: NotBorder.focusWidth + 1, color: accent),
              ),
              Padding(
                padding: const EdgeInsets.fromLTRB(
                  NotSpacing.md + NotBorder.focusWidth + 1,
                  NotSpacing.md,
                  NotSpacing.md,
                  NotSpacing.md,
                ),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Row(
                      children: [
                        Icon(icon, size: NotIconSize.sm, color: accent),
                        const SizedBox(width: NotSpacing.xs),
                        Text(
                          label,
                          style: textTheme.labelLarge?.copyWith(color: accent),
                        ),
                      ],
                    ),
                    if (body.trim().isNotEmpty) ...[
                      const SizedBox(height: NotSpacing.xs),
                      MarkdownBody(
                        data: body.trim(),
                        selectable: false,
                        softLineBreak: true,
                        styleSheet: MarkdownStyleSheet(
                          p: bodyStyle,
                          strong: bodyStyle?.copyWith(
                            fontWeight: FontWeight.w600,
                          ),
                          em: bodyStyle?.copyWith(fontStyle: FontStyle.italic),
                          code: codeStyle,
                          a: bodyStyle?.copyWith(
                            color: scheme.primary,
                            decoration: TextDecoration.underline,
                          ),
                        ),
                      ),
                    ],
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
