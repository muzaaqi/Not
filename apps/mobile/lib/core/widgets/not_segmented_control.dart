import 'package:material_ui/material_ui.dart';

import '../theme/theme.dart';

class NotSegment<T> {
  const NotSegment({required this.value, required this.label, this.icon});

  final T value;
  final String label;
  final IconData? icon;
}

enum NotSegmentedVariant { pill, line }

class NotSegmentedControl<T> extends StatelessWidget {
  const NotSegmentedControl({
    super.key,
    required this.segments,
    required this.selected,
    required this.onChanged,
    this.variant = NotSegmentedVariant.pill,
    this.enabled = true,
  });

  final List<NotSegment<T>> segments;
  final T selected;
  final ValueChanged<T> onChanged;
  final NotSegmentedVariant variant;
  final bool enabled;

  @override
  Widget build(BuildContext context) {
    final scheme = context.colorScheme;
    final textTheme = context.textTheme;
    final disableAnimations = MediaQuery.disableAnimationsOf(context);
    final duration = disableAnimations ? Duration.zero : NotDuration.fast;

    final row = Row(
      children: [
        for (final segment in segments)
          Expanded(
            child: _SegmentItem<T>(
              segment: segment,
              isSelected: segment.value == selected,
              enabled: enabled,
              onChanged: onChanged,
              variant: variant,
              scheme: scheme,
              textTheme: textTheme,
              duration: duration,
            ),
          ),
      ],
    );

    if (variant == NotSegmentedVariant.line) {
      return DecoratedBox(
        decoration: BoxDecoration(
          border: Border(
            bottom: BorderSide(
              color: scheme.outlineVariant,
              width: NotBorder.width,
            ),
          ),
        ),
        child: row,
      );
    }

    return Material(
      color: scheme.surfaceContainerHighest,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(NotRadius.full),
      ),
      clipBehavior: Clip.antiAlias,
      child: Padding(padding: const EdgeInsets.all(NotSpacing.xs), child: row),
    );
  }
}

class _SegmentItem<T> extends StatelessWidget {
  const _SegmentItem({
    required this.segment,
    required this.isSelected,
    required this.enabled,
    required this.onChanged,
    required this.variant,
    required this.scheme,
    required this.textTheme,
    required this.duration,
  });

  final NotSegment<T> segment;
  final bool isSelected;
  final bool enabled;
  final ValueChanged<T> onChanged;
  final NotSegmentedVariant variant;
  final ColorScheme scheme;
  final TextTheme textTheme;
  final Duration duration;

  @override
  Widget build(BuildContext context) {
    final foreground = !enabled
        ? scheme.onSurfaceVariant.withValues(alpha: 0.6)
        : (isSelected ? scheme.onSurface : scheme.onSurfaceVariant);
    final isLine = variant == NotSegmentedVariant.line;
    final targetColor = isLine
        ? Colors.transparent
        : (isSelected
              ? (scheme.brightness == Brightness.dark
                    ? NotBorder.inputFill(scheme)
                    : scheme.surfaceContainerLow)
              : Colors.transparent);
    final borderRadius = BorderRadius.circular(isLine ? 0 : NotRadius.full);

    final content = InkWell(
      onTap: enabled ? () => onChanged(segment.value) : null,
      borderRadius: borderRadius,
      focusColor: scheme.primary.withValues(alpha: 0.12),
      child: ConstrainedBox(
        constraints: const BoxConstraints(minHeight: NotSizes.minTouchTarget),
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
                    fontWeight: isSelected ? FontWeight.w700 : FontWeight.w500,
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );

    return Semantics(
      button: true,
      enabled: enabled,
      selected: isSelected,
      label: segment.label,
      excludeSemantics: true,
      child: isLine
          ? DecoratedBox(
              decoration: BoxDecoration(
                border: Border(
                  bottom: BorderSide(
                    color: isSelected ? scheme.primary : Colors.transparent,
                    width: NotBorder.focusWidth,
                  ),
                ),
              ),
              child: Material(color: Colors.transparent, child: content),
            )
          : TweenAnimationBuilder<Color?>(
              tween: ColorTween(end: targetColor),
              duration: duration,
              curve: NotCurves.standard,
              builder: (context, animatedColor, child) {
                return Material(
                  color: animatedColor ?? targetColor,
                  shape: RoundedRectangleBorder(borderRadius: borderRadius),
                  clipBehavior: Clip.antiAlias,
                  child: child,
                );
              },
              child: content,
            ),
    );
  }
}
