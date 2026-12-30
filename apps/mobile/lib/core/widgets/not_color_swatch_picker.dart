import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:material_ui/material_ui.dart';

import '../strings/app_strings.dart';
import '../theme/theme.dart';

class NotColorSwatchPicker extends StatelessWidget {
  const NotColorSwatchPicker({
    super.key,
    required this.selectedColor,
    required this.onSelected,
    this.enabled = true,
  });

  final NotCardColor? selectedColor;
  final ValueChanged<NotCardColor?> onSelected;
  final bool enabled;

  String _labelFor(NotCardColor? color) {
    return switch (color) {
      null => AppStrings.cardColorDefault,
      NotCardColor.slate => AppStrings.cardColorSlate,
      NotCardColor.lavender => AppStrings.cardColorLavender,
      NotCardColor.sky => AppStrings.cardColorSky,
      NotCardColor.sage => AppStrings.cardColorSage,
      NotCardColor.amber => AppStrings.cardColorAmber,
      NotCardColor.rose => AppStrings.cardColorRose,
    };
  }

  @override
  Widget build(BuildContext context) {
    final scheme = context.colorScheme;
    final options = <NotCardColor?>[null, ...NotCardColor.values];

    return Opacity(
      opacity: enabled ? 1 : 0.5,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        mainAxisSize: MainAxisSize.min,
        children: [
          Text(
            AppStrings.cardColorLabel,
            style: context.textTheme.labelMedium?.copyWith(
              color: scheme.onSurfaceVariant,
            ),
          ),
          const SizedBox(height: NotSpacing.xs),
          Wrap(
            spacing: NotSpacing.xs,
            runSpacing: NotSpacing.xs,
            children: [
              for (final option in options)
                _ColorSwatchOption(
                  label: _labelFor(option),
                  color: option,
                  isSelected: selectedColor == option,
                  enabled: enabled,
                  onTap: () => onSelected(option),
                ),
            ],
          ),
        ],
      ),
    );
  }
}

class _ColorSwatchOption extends StatelessWidget {
  const _ColorSwatchOption({
    required this.label,
    required this.color,
    required this.isSelected,
    required this.enabled,
    required this.onTap,
  });

  final String label;
  final NotCardColor? color;
  final bool isSelected;
  final bool enabled;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final scheme = context.colorScheme;
    final resolved = resolveCardColors(context, color);
    final fillColor = resolved.background ?? scheme.surfaceContainerLow;
    final iconColor = resolved.foreground ?? scheme.onSurface;
    final borderColor = isSelected
        ? scheme.primary
        : (color == null ? NotBorder.ringColor(scheme) : Colors.transparent);

    return Semantics(
      button: true,
      selected: isSelected,
      enabled: enabled,
      label: label,
      child: InkWell(
        onTap: enabled ? onTap : null,
        customBorder: const CircleBorder(),
        child: SizedBox(
          width: NotSizes.minTouchTarget,
          height: NotSizes.minTouchTarget,
          child: Center(
            child: AnimatedContainer(
              duration: NotDuration.fast,
              width: 32,
              height: 32,
              decoration: BoxDecoration(
                color: fillColor,
                shape: BoxShape.circle,
                border: Border.all(
                  color: borderColor,
                  width: isSelected ? NotBorder.focusWidth : NotBorder.width,
                ),
              ),
              child: isSelected
                  ? Icon(
                      LucideIcons.check,
                      size: NotIconSize.sm,
                      color: iconColor,
                    )
                  : null,
            ),
          ),
        ),
      ),
    );
  }
}
