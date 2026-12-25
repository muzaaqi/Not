import 'package:material_ui/material_ui.dart';

import '../theme/theme.dart';

enum NotBadgeVariant { neutral, todo, doing, done, agent, primarySoft }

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

    final (background, foreground) = switch (variant) {
      NotBadgeVariant.neutral || NotBadgeVariant.todo => (
        scheme.surfaceContainerHighest,
        scheme.onSurfaceVariant,
      ),
      NotBadgeVariant.doing => (
        notColors.warningSoft,
        notColors.warningSoftForeground,
      ),
      NotBadgeVariant.done => (
        notColors.successSoft,
        notColors.successSoftForeground,
      ),
      NotBadgeVariant.agent => (
        notColors.agentSoft,
        notColors.agentSoftForeground,
      ),
      NotBadgeVariant.primarySoft => (
        notColors.primarySoft,
        notColors.primarySoftForeground,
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
