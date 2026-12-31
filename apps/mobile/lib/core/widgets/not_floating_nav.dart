import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:material_ui/material_ui.dart';

import '../theme/theme.dart';

class NotNavDestination {
  const NotNavDestination({required this.label, required this.icon});

  final String label;
  final IconData icon;
}

class NotFloatingNav extends StatefulWidget {
  const NotFloatingNav({
    super.key,
    required this.destinations,
    required this.selectedIndex,
    required this.onSelect,
    required this.onAddPressed,
    required this.addSemanticLabel,
  }) : assert(addSemanticLabel != '', 'Add button requires a semantic label.');

  final List<NotNavDestination> destinations;
  final int selectedIndex;
  final ValueChanged<int> onSelect;
  final VoidCallback onAddPressed;
  final String addSemanticLabel;

  @override
  State<NotFloatingNav> createState() => _NotFloatingNavState();
}

class _NotFloatingNavState extends State<NotFloatingNav> {
  double? _dragFraction;
  int? _lastDragIndex;

  int _indexFromLocalX(double localX, double totalWidth) {
    final count = widget.destinations.length;
    if (count <= 1 || totalWidth <= 0) {
      return 0;
    }
    final normalized = (localX / totalWidth).clamp(0.0, 0.9999);
    return (normalized * count).floor().clamp(0, count - 1);
  }

  void _updateDrag(double localX, double totalWidth) {
    final count = widget.destinations.length;
    if (count <= 1 || totalWidth <= 0) {
      return;
    }
    final itemWidth = totalWidth / count;
    final clampedOffset = (localX - itemWidth / 2).clamp(
      0.0,
      totalWidth - itemWidth,
    );
    final fraction = clampedOffset / (totalWidth - itemWidth);
    final hoveredIndex = _indexFromLocalX(localX, totalWidth);
    setState(() {
      _dragFraction = fraction;
      _lastDragIndex = hoveredIndex;
    });
  }

  void _finishDrag() {
    final targetIndex = _lastDragIndex;
    setState(() {
      _dragFraction = null;
      _lastDragIndex = null;
    });
    if (targetIndex != null && targetIndex != widget.selectedIndex) {
      widget.onSelect(targetIndex);
    }
  }

  @override
  Widget build(BuildContext context) {
    final scheme = context.colorScheme;
    final notColors = context.notColors;
    final textTheme = context.textTheme;
    final disableAnimations = MediaQuery.disableAnimationsOf(context);
    final duration = disableAnimations ? Duration.zero : NotDuration.fast;
    final shadows = NotShadows.floating(scheme);
    final count = widget.destinations.length;
    final activeIndex = _lastDragIndex ?? widget.selectedIndex;
    final alignmentX = count <= 1
        ? 0.0
        : -1.0 +
              2.0 *
                  (_dragFraction ??
                      (widget.selectedIndex / (count - 1).toDouble()));

    return Row(
      children: [
        Expanded(
          child: DecoratedBox(
            decoration: BoxDecoration(
              borderRadius: BorderRadius.circular(NotRadius.full),
              boxShadow: shadows,
            ),
            child: Material(
              color: scheme.surfaceContainerLow,
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(NotRadius.full),
                side: BorderSide(
                  color: NotBorder.ringColor(scheme),
                  width: NotBorder.width,
                ),
              ),
              clipBehavior: Clip.antiAlias,
              child: ConstrainedBox(
                constraints: const BoxConstraints(
                  minHeight: NotSizes.floatingNavHeight,
                ),
                child: Padding(
                  padding: const EdgeInsets.all(NotSpacing.xs),
                  child: LayoutBuilder(
                    builder: (context, constraints) {
                      final totalWidth = constraints.maxWidth;
                      final pillWidth = count == 0
                          ? totalWidth
                          : totalWidth / count;

                      return GestureDetector(
                        behavior: HitTestBehavior.opaque,
                        onHorizontalDragStart: (details) =>
                            _updateDrag(details.localPosition.dx, totalWidth),
                        onHorizontalDragUpdate: (details) =>
                            _updateDrag(details.localPosition.dx, totalWidth),
                        onHorizontalDragEnd: (_) => _finishDrag(),
                        onHorizontalDragCancel: _finishDrag,
                        child: Stack(
                          children: [
                            Positioned.fill(
                              child: AnimatedAlign(
                                alignment: Alignment(alignmentX, 0),
                                duration: _dragFraction != null
                                    ? Duration.zero
                                    : duration,
                                curve: NotCurves.standard,
                                child: SizedBox(
                                  width: pillWidth,
                                  height: double.infinity,
                                  child: DecoratedBox(
                                    decoration: BoxDecoration(
                                      color: notColors.primarySoft,
                                      borderRadius: BorderRadius.circular(
                                        NotRadius.full,
                                      ),
                                    ),
                                  ),
                                ),
                              ),
                            ),
                            IntrinsicHeight(
                              child: Row(
                                crossAxisAlignment: CrossAxisAlignment.stretch,
                                children: [
                                  for (var index = 0; index < count; index++)
                                    Expanded(
                                      child: _NavTabItem(
                                        destination: widget.destinations[index],
                                        isSelected: index == activeIndex,
                                        onTap: () => widget.onSelect(index),
                                        scheme: scheme,
                                        notColors: notColors,
                                        textTheme: textTheme,
                                      ),
                                    ),
                                ],
                              ),
                            ),
                          ],
                        ),
                      );
                    },
                  ),
                ),
              ),
            ),
          ),
        ),
        const SizedBox(width: NotSizes.floatingNavGap),
        Semantics(
          button: true,
          label: widget.addSemanticLabel,
          excludeSemantics: true,
          child: DecoratedBox(
            decoration: BoxDecoration(
              shape: BoxShape.circle,
              boxShadow: shadows,
            ),
            child: SizedBox(
              width: NotSizes.detachedAddSize,
              height: NotSizes.detachedAddSize,
              child: Material(
                color: scheme.primary,
                shape: const CircleBorder(),
                clipBehavior: Clip.antiAlias,
                child: InkWell(
                  onTap: widget.onAddPressed,
                  customBorder: const CircleBorder(),
                  focusColor: scheme.onPrimary.withValues(alpha: 0.16),
                  child: Center(
                    child: Icon(
                      LucideIcons.plus,
                      size: NotIconSize.xl,
                      color: scheme.onPrimary,
                    ),
                  ),
                ),
              ),
            ),
          ),
        ),
      ],
    );
  }
}

class _NavTabItem extends StatelessWidget {
  const _NavTabItem({
    required this.destination,
    required this.isSelected,
    required this.onTap,
    required this.scheme,
    required this.notColors,
    required this.textTheme,
  });

  final NotNavDestination destination;
  final bool isSelected;
  final VoidCallback onTap;
  final ColorScheme scheme;
  final NotColors notColors;
  final TextTheme textTheme;

  @override
  Widget build(BuildContext context) {
    final foreground = isSelected
        ? notColors.primarySoftForeground
        : scheme.onSurfaceVariant;
    final borderRadius = BorderRadius.circular(NotRadius.full);

    return Semantics(
      button: true,
      selected: isSelected,
      label: destination.label,
      excludeSemantics: true,
      child: Material(
        color: Colors.transparent,
        shape: RoundedRectangleBorder(borderRadius: borderRadius),
        clipBehavior: Clip.antiAlias,
        child: InkWell(
          onTap: onTap,
          borderRadius: borderRadius,
          focusColor: scheme.primary.withValues(alpha: 0.12),
          child: ConstrainedBox(
            constraints: const BoxConstraints(
              minHeight: NotSizes.minTouchTarget,
            ),
            child: Padding(
              padding: const EdgeInsets.symmetric(
                horizontal: NotSpacing.xs,
                vertical: NotSpacing.xs + NotSpacing.xxs,
              ),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  Icon(
                    destination.icon,
                    size: NotIconSize.lg,
                    color: foreground,
                  ),
                  const SizedBox(height: NotSpacing.xxs),
                  Text(
                    destination.label,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: textTheme.labelSmall?.copyWith(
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
    );
  }
}
