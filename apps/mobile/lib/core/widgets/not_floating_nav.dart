import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:material_ui/material_ui.dart';

import '../theme/theme.dart';

class NotNavDestination {
  const NotNavDestination({required this.label, required this.icon});

  final String label;
  final IconData icon;
}

class NotFloatingNav extends StatelessWidget {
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
  Widget build(BuildContext context) {
    final scheme = context.colorScheme;
    final notColors = context.notColors;
    final textTheme = context.textTheme;
    final disableAnimations = MediaQuery.disableAnimationsOf(context);
    final duration = disableAnimations ? Duration.zero : NotDuration.fast;
    final shadowColor = scheme.shadow.withValues(alpha: 0.12);

    return Row(
      children: [
        Expanded(
          child: DecoratedBox(
            decoration: BoxDecoration(
              borderRadius: BorderRadius.circular(NotRadius.pill),
              boxShadow: [
                BoxShadow(
                  color: shadowColor,
                  blurRadius: 18,
                  offset: const Offset(0, 6),
                ),
              ],
            ),
            child: Material(
              color: scheme.surfaceContainerLow,
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(NotRadius.pill),
                side: BorderSide(color: scheme.outlineVariant),
              ),
              clipBehavior: Clip.antiAlias,
              child: ConstrainedBox(
                constraints: const BoxConstraints(
                  minHeight: NotSizes.floatingNavHeight,
                ),
                child: Padding(
                  padding: const EdgeInsets.all(NotSpacing.xs),
                  child: Row(
                    children: [
                      for (var index = 0; index < destinations.length; index++)
                        Expanded(
                          child: _NavTabItem(
                            destination: destinations[index],
                            isSelected: index == selectedIndex,
                            onTap: () => onSelect(index),
                            scheme: scheme,
                            notColors: notColors,
                            textTheme: textTheme,
                            duration: duration,
                          ),
                        ),
                    ],
                  ),
                ),
              ),
            ),
          ),
        ),
        const SizedBox(width: NotSizes.floatingNavGap),
        Semantics(
          button: true,
          label: addSemanticLabel,
          excludeSemantics: true,
          child: DecoratedBox(
            decoration: BoxDecoration(
              shape: BoxShape.circle,
              boxShadow: [
                BoxShadow(
                  color: shadowColor,
                  blurRadius: 18,
                  offset: const Offset(0, 6),
                ),
              ],
            ),
            child: SizedBox(
              width: NotSizes.detachedAddSize,
              height: NotSizes.detachedAddSize,
              child: Material(
                color: scheme.primary,
                shape: const CircleBorder(),
                clipBehavior: Clip.antiAlias,
                child: InkWell(
                  onTap: onAddPressed,
                  customBorder: const CircleBorder(),
                  focusColor: scheme.onPrimary.withValues(alpha: 0.16),
                  child: Center(
                    child: Icon(
                      LucideIcons.plus,
                      size: 24,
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
    required this.duration,
  });

  final NotNavDestination destination;
  final bool isSelected;
  final VoidCallback onTap;
  final ColorScheme scheme;
  final NotColors notColors;
  final TextTheme textTheme;
  final Duration duration;

  @override
  Widget build(BuildContext context) {
    final foreground = isSelected
        ? notColors.primarySoftForeground
        : scheme.onSurfaceVariant;
    final targetColor = isSelected ? notColors.primarySoft : Colors.transparent;
    final borderRadius = BorderRadius.circular(NotRadius.pill);

    return Semantics(
      button: true,
      selected: isSelected,
      label: destination.label,
      excludeSemantics: true,
      child: TweenAnimationBuilder<Color?>(
        tween: ColorTween(end: targetColor),
        duration: duration,
        curve: Curves.easeOut,
        builder: (context, animatedColor, child) {
          return Material(
            color: animatedColor ?? targetColor,
            shape: RoundedRectangleBorder(borderRadius: borderRadius),
            clipBehavior: Clip.antiAlias,
            child: child,
          );
        },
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
                vertical: NotSpacing.xs + 2,
              ),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  Icon(destination.icon, size: 20, color: foreground),
                  const SizedBox(height: 2),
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
