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

    return Container(
      constraints: const BoxConstraints(minHeight: NotSizes.minTouchTarget),
      padding: const EdgeInsets.all(NotSpacing.xs),
      decoration: BoxDecoration(
        color: scheme.surfaceContainerHighest,
        borderRadius: BorderRadius.circular(NotRadius.pill),
        border: Border.all(color: scheme.outlineVariant),
      ),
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
    final borderRadius = BorderRadius.circular(NotRadius.pill);

    return Semantics(
      button: true,
      selected: isSelected,
      label: segment.label,
      excludeSemantics: true,
      child: InkWell(
        onTap: () => onChanged(segment.value),
        borderRadius: borderRadius,
        focusColor: scheme.primary.withValues(alpha: 0.12),
        child: ConstrainedBox(
          constraints: const BoxConstraints(
            minHeight: NotSizes.minTouchTarget - (NotSpacing.xs * 2),
          ),
          child: AnimatedContainer(
            duration: duration,
            curve: Curves.easeOut,
            padding: const EdgeInsets.symmetric(
              horizontal: NotSpacing.sm,
              vertical: NotSpacing.sm,
            ),
            decoration: BoxDecoration(
              color: isSelected
                  ? scheme.surfaceContainerLow
                  : Colors.transparent,
              borderRadius: borderRadius,
              border: isSelected
                  ? Border.all(color: scheme.outlineVariant)
                  : null,
            ),
            child: Row(
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                if (segment.icon != null) ...[
                  Icon(segment.icon, size: 15, color: foreground),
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
    );
  }
}
