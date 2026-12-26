import 'package:material_ui/material_ui.dart';

import '../theme/theme.dart';

enum NotBadgeVariant {
  neutral,
  todo,
  doing,
  done,
  agent,
  primarySoft,
  outline,
  destructive,
}

class NotBadge extends StatelessWidget {
  const NotBadge({
    super.key,
    required this.label,
    this.icon,
    this.variant = NotBadgeVariant.neutral,
  });

  final String label;
  final IconData? icon;
  final NotBadgeVariant variant;

  @override
  Widget build(BuildContext context) {
    final scheme = context.colorScheme;
    final notColors = context.notColors;
    final textTheme = context.textTheme;

    final (background, foreground, borderColor) = switch (variant) {
      NotBadgeVariant.neutral || NotBadgeVariant.todo => (
        scheme.surfaceContainerHighest,
        scheme.onSurfaceVariant,
        Colors.transparent,
      ),
      NotBadgeVariant.doing => (
        notColors.warningSoft,
        notColors.warningSoftForeground,
        Colors.transparent,
      ),
      NotBadgeVariant.done => (
        notColors.successSoft,
        notColors.successSoftForeground,
        Colors.transparent,
      ),
      NotBadgeVariant.agent => (
        notColors.agentSoft,
        notColors.agentSoftForeground,
        Colors.transparent,
      ),
      NotBadgeVariant.primarySoft => (
        notColors.primarySoft,
        notColors.primarySoftForeground,
        Colors.transparent,
      ),
      NotBadgeVariant.outline => (
        Colors.transparent,
        scheme.onSurface,
        scheme.outlineVariant,
      ),
      NotBadgeVariant.destructive => (
        scheme.errorContainer,
        scheme.onErrorContainer,
        Colors.transparent,
      ),
    };

    return Container(
      padding: const EdgeInsets.symmetric(
        horizontal: NotSpacing.sm,
        vertical: NotSpacing.xs,
      ),
      decoration: BoxDecoration(
        color: background,
        borderRadius: BorderRadius.circular(NotRadius.full),
        border: Border.all(color: borderColor, width: NotBorder.width),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          if (icon != null) ...[
            Icon(icon, size: NotIconSize.xs, color: foreground),
            const SizedBox(width: NotSpacing.xs),
          ],
          Flexible(
            child: Text(
              label,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: textTheme.labelMedium?.copyWith(color: foreground),
            ),
          ),
        ],
      ),
    );
  }
}
