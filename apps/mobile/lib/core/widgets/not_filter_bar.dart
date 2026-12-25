import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:material_ui/material_ui.dart';

import '../theme/theme.dart';

class NotFilterOption<T> {
  const NotFilterOption({required this.value, required this.label, this.icon});

  final T value;
  final String label;
  final IconData? icon;
}

class NotFilterBar<T> extends StatelessWidget {
  const NotFilterBar({
    super.key,
    required this.options,
    required this.selected,
    required this.onSelected,
  });

  final List<NotFilterOption<T>> options;
  final T selected;
  final ValueChanged<T> onSelected;

  @override
  Widget build(BuildContext context) {
    final scheme = context.colorScheme;
    final notColors = context.notColors;
    final textTheme = context.textTheme;
    final disableAnimations = MediaQuery.disableAnimationsOf(context);
    final duration = disableAnimations ? Duration.zero : NotDuration.fast;

    return SingleChildScrollView(
      scrollDirection: Axis.horizontal,
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          for (var index = 0; index < options.length; index++) ...[
            if (index > 0) const SizedBox(width: NotSpacing.sm),
            _FilterChipItem<T>(
              option: options[index],
              isSelected: options[index].value == selected,
              onSelected: onSelected,
              scheme: scheme,
              notColors: notColors,
              textTheme: textTheme,
              duration: duration,
            ),
          ],
        ],
      ),
    );
  }
}

class _FilterChipItem<T> extends StatelessWidget {
  const _FilterChipItem({
    required this.option,
    required this.isSelected,
    required this.onSelected,
    required this.scheme,
    required this.notColors,
    required this.textTheme,
    required this.duration,
  });

  final NotFilterOption<T> option;
  final bool isSelected;
  final ValueChanged<T> onSelected;
  final ColorScheme scheme;
  final NotColors notColors;
  final TextTheme textTheme;
  final Duration duration;

  @override
  Widget build(BuildContext context) {
    final background = isSelected
        ? notColors.primarySoft
        : scheme.surfaceContainerLow;
    final foreground = isSelected
        ? notColors.primarySoftForeground
        : scheme.onSurfaceVariant;
    final borderColor = isSelected
        ? scheme.primary.withValues(alpha: 0.35)
        : scheme.outlineVariant;
    final borderRadius = BorderRadius.circular(NotRadius.full);

    return Semantics(
      button: true,
      selected: isSelected,
      label: option.label,
      excludeSemantics: true,
      child: Material(
        color: Colors.transparent,
        borderRadius: borderRadius,
        child: InkWell(
          onTap: () => onSelected(option.value),
          borderRadius: borderRadius,
          focusColor: scheme.primary.withValues(alpha: 0.12),
          child: ConstrainedBox(
            constraints: const BoxConstraints(
              minHeight: NotSizes.minTouchTarget,
              minWidth: NotSizes.minTouchTarget,
            ),
            child: Center(
              child: TweenAnimationBuilder<Color?>(
                tween: ColorTween(end: background),
                duration: duration,
                curve: NotCurves.standard,
                builder: (context, animatedColor, child) {
                  return Ink(
                    padding: const EdgeInsets.symmetric(
                      horizontal: NotSpacing.md,
                      vertical: NotSpacing.sm,
                    ),
                    decoration: BoxDecoration(
                      color: animatedColor ?? background,
                      borderRadius: borderRadius,
                      border: Border.all(color: borderColor),
                    ),
                    child: child,
                  );
                },
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    if (isSelected) ...[
                      Icon(
                        LucideIcons.check,
                        size: NotIconSize.xs,
                        color: foreground,
                      ),
                      const SizedBox(width: NotSpacing.xs),
                    ] else if (option.icon != null) ...[
                      Icon(
                        option.icon,
                        size: NotIconSize.xs,
                        color: foreground,
                      ),
                      const SizedBox(width: NotSpacing.xs),
                    ],
                    Text(
                      option.label,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: textTheme.labelMedium?.copyWith(
                        color: foreground,
                        fontWeight: isSelected
                            ? FontWeight.w700
                            : FontWeight.w500,
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}
