import 'package:material_ui/material_ui.dart';

import '../theme/theme.dart';

class NotSegment<T> {
  const NotSegment({required this.value, required this.label, this.icon});

  final T value;
  final String label;
  final IconData? icon;
}

class NotSegmentedControl<T> extends StatelessWidget {
  const NotSegmentedControl({
    super.key,
    required this.segments,
    required this.selected,
    required this.onChanged,
  });

  final List<NotSegment<T>> segments;
  final T selected;
  final ValueChanged<T> onChanged;

  @override
  Widget build(BuildContext context) {
    final scheme = context.colorScheme;
    final textTheme = context.textTheme;
    final disableAnimations = MediaQuery.disableAnimationsOf(context);
    final duration = disableAnimations ? Duration.zero : NotDuration.fast;

    return Material(
      color: scheme.surfaceContainerHighest,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(NotRadius.full),
        side: BorderSide(
          color: NotBorder.ringColor(scheme),
          width: NotBorder.width,
        ),
      ),
      clipBehavior: Clip.antiAlias,
      child: Padding(
        padding: const EdgeInsets.all(NotSpacing.xs),
        child: Row(
          children: [
            for (final segment in segments)
              Expanded(
                child: _SegmentItem<T>(
                  segment: segment,
                  isSelected: segment.value == selected,
                  onChanged: onChanged,
                  scheme: scheme,
                  textTheme: textTheme,
                  duration: duration,
                ),
              ),
          ],
        ),
      ),
    );
  }
}

class _SegmentItem<T> extends StatelessWidget {
  const _SegmentItem({
    required this.segment,
    required this.isSelected,
    required this.onChanged,
    required this.scheme,
    required this.textTheme,
    required this.duration,
  });

  final NotSegment<T> segment;
  final bool isSelected;
  final ValueChanged<T> onChanged;
  final ColorScheme scheme;
  final TextTheme textTheme;
  final Duration duration;

  @override
  Widget build(BuildContext context) {
    final foreground = isSelected ? scheme.onSurface : scheme.onSurfaceVariant;
    final targetColor = isSelected
        ? scheme.surfaceContainerLow
        : Colors.transparent;
    final borderRadius = BorderRadius.circular(NotRadius.full);

    return Semantics(
      button: true,
      selected: isSelected,
      label: segment.label,
      excludeSemantics: true,
      child: TweenAnimationBuilder<Color?>(
        tween: ColorTween(end: targetColor),
        duration: duration,
        curve: NotCurves.standard,
        builder: (context, animatedColor, child) {
          return Material(
            color: animatedColor ?? targetColor,
            shape: RoundedRectangleBorder(
              borderRadius: borderRadius,
              side: isSelected
                  ? BorderSide(
                      color: NotBorder.ringColor(scheme),
                      width: NotBorder.width,
                    )
                  : BorderSide.none,
            ),
            clipBehavior: Clip.antiAlias,
            child: child,
          );
        },
        child: InkWell(
          onTap: () => onChanged(segment.value),
          borderRadius: borderRadius,
          focusColor: scheme.primary.withValues(alpha: 0.12),
          child: ConstrainedBox(
            constraints: const BoxConstraints(
              minHeight: NotSizes.minTouchTarget,
            ),
            child: Padding(
              padding: const EdgeInsets.symmetric(
                horizontal: NotSpacing.sm,
                vertical: NotSpacing.sm,
              ),
              child: Row(
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  if (segment.icon != null) ...[
                    Icon(segment.icon, size: NotIconSize.sm, color: foreground),
                    const SizedBox(width: NotSpacing.xs),
                  ],
                  Flexible(
                    child: Text(
                      segment.label,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: textTheme.labelMedium?.copyWith(
                        color: foreground,
                        fontWeight: isSelected
                            ? FontWeight.w700
                            : FontWeight.w500,
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}
