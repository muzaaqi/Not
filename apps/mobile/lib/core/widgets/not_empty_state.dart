import 'package:material_ui/material_ui.dart';

import '../theme/theme.dart';
import 'not_button.dart';

enum NotEmptyMediaVariant { plain, icon }

class NotEmptyState extends StatelessWidget {
  const NotEmptyState({
    super.key,
    required this.icon,
    required this.title,
    required this.description,
    this.mediaVariant = NotEmptyMediaVariant.plain,
    this.actionLabel,
    this.onAction,
  });

  final IconData icon;
  final String title;
  final String description;
  final NotEmptyMediaVariant mediaVariant;
  final String? actionLabel;
  final VoidCallback? onAction;

  @override
  Widget build(BuildContext context) {
    final scheme = context.colorScheme;
    final textTheme = context.textTheme;

    final media = switch (mediaVariant) {
      NotEmptyMediaVariant.plain => Icon(
        icon,
        size: NotIconSize.xxl,
        color: scheme.onSurfaceVariant,
      ),
      NotEmptyMediaVariant.icon => Container(
        width: NotSizes.emptyMediaSize,
        height: NotSizes.emptyMediaSize,
        decoration: BoxDecoration(
          color: scheme.surfaceContainerHighest,
          borderRadius: BorderRadius.circular(NotRadius.xl),
        ),
        alignment: Alignment.center,
        child: Icon(icon, size: NotIconSize.lg, color: scheme.onSurface),
      ),
    };

    return Center(
      child: SingleChildScrollView(
        padding: const EdgeInsets.symmetric(
          horizontal: NotSpacing.xxl,
          vertical: NotSpacing.xl,
        ),
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 320),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              media,
              const SizedBox(height: NotSpacing.lg),
              Text(
                title,
                textAlign: TextAlign.center,
                style: textTheme.headlineSmall,
              ),
              const SizedBox(height: NotSpacing.sm),
              Text(
                description,
                textAlign: TextAlign.center,
                style: textTheme.bodyMedium?.copyWith(
                  color: scheme.onSurfaceVariant,
                ),
              ),
              if (actionLabel != null && onAction != null) ...[
                const SizedBox(height: NotSpacing.xl),
                NotButton(label: actionLabel, onPressed: onAction),
              ],
            ],
          ),
        ),
      ),
    );
  }
}
