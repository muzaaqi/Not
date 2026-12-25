import 'package:material_ui/material_ui.dart';

import '../theme/theme.dart';

enum NotButtonVariant { primary, secondary, ghost, destructive, icon }

class NotButton extends StatelessWidget {
  const NotButton({
    super.key,
    this.label,
    this.icon,
    this.variant = NotButtonVariant.primary,
    this.onPressed,
    this.isLoading = false,
    this.expand = false,
    this.semanticLabel,
  }) : assert(
         variant != NotButtonVariant.icon ||
             (semanticLabel != null && semanticLabel != ''),
         'Icon buttons require a non-empty semanticLabel.',
       ),
       assert(
         variant == NotButtonVariant.icon ||
             (label != null && label != '') ||
             icon != null,
         'Buttons require a label or icon.',
       );

  final String? label;
  final IconData? icon;
  final NotButtonVariant variant;
  final VoidCallback? onPressed;
  final bool isLoading;
  final bool expand;
  final String? semanticLabel;

  bool get _isInteractive => onPressed != null && !isLoading;

  @override
  Widget build(BuildContext context) {
    final scheme = context.colorScheme;
    final textTheme = context.textTheme;
    final isVisuallyDisabled = onPressed == null && !isLoading;

    final (background, foreground, borderColor) = switch (variant) {
      NotButtonVariant.primary => (
        scheme.primary,
        scheme.onPrimary,
        Colors.transparent,
      ),
      NotButtonVariant.secondary => (
        scheme.secondaryContainer,
        scheme.onSecondaryContainer,
        scheme.outlineVariant,
      ),
      NotButtonVariant.ghost => (
        Colors.transparent,
        scheme.onSurface,
        Colors.transparent,
      ),
      NotButtonVariant.destructive => (
        scheme.errorContainer,
        scheme.onErrorContainer,
        Colors.transparent,
      ),
      NotButtonVariant.icon => (
        Colors.transparent,
        scheme.onSurface,
        Colors.transparent,
      ),
    };

    final effectiveBackground = isVisuallyDisabled
        ? (variant == NotButtonVariant.ghost || variant == NotButtonVariant.icon
              ? Colors.transparent
              : scheme.surfaceContainerHighest)
        : background;
    final effectiveForeground = isVisuallyDisabled
        ? scheme.onSurfaceVariant
        : foreground;
    final effectiveBorder =
        isVisuallyDisabled &&
            variant != NotButtonVariant.ghost &&
            variant != NotButtonVariant.icon
        ? scheme.outlineVariant
        : borderColor;

    final focusColor = variant == NotButtonVariant.primary
        ? scheme.onPrimary.withValues(alpha: 0.16)
        : scheme.primary.withValues(alpha: 0.12);

    final borderRadius = BorderRadius.circular(
      variant == NotButtonVariant.icon ? NotRadius.pill : NotRadius.md,
    );

    final idleContent = _buildContent(effectiveForeground, textTheme);
    final content = Stack(
      alignment: Alignment.center,
      children: [
        Opacity(opacity: isLoading ? 0 : 1, child: idleContent),
        if (isLoading)
          SizedBox(
            width: 18,
            height: 18,
            child: CircularProgressIndicator(
              strokeWidth: 2,
              valueColor: AlwaysStoppedAnimation<Color>(effectiveForeground),
            ),
          ),
      ],
    );

    final horizontalPadding = variant == NotButtonVariant.icon
        ? 0.0
        : NotSpacing.lg;

    Widget button = Material(
      color: effectiveBackground,
      shape: RoundedRectangleBorder(
        borderRadius: borderRadius,
        side: BorderSide(color: effectiveBorder),
      ),
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        onTap: _isInteractive ? onPressed : null,
        focusColor: focusColor,
        borderRadius: borderRadius,
        child: ConstrainedBox(
          constraints: const BoxConstraints(
            minWidth: NotSizes.minTouchTarget,
            minHeight: NotSizes.minTouchTarget,
          ),
          child: Padding(
            padding: EdgeInsets.symmetric(
              horizontal: horizontalPadding,
              vertical: NotSpacing.sm,
            ),
            child: Center(widthFactor: expand ? null : 1, child: content),
          ),
        ),
      ),
    );

    if (expand) {
      button = SizedBox(width: double.infinity, child: button);
    }

    final effectiveLabel = semanticLabel ?? label;

    return Semantics(
      button: true,
      enabled: _isInteractive,
      label: effectiveLabel,
      excludeSemantics: effectiveLabel != null,
      child: button,
    );
  }

  Widget _buildContent(Color foreground, TextTheme textTheme) {
    if (variant == NotButtonVariant.icon) {
      return Icon(icon, size: 20, color: foreground);
    }

    final textWidget = label == null
        ? null
        : Text(
            label!,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: textTheme.labelLarge?.copyWith(color: foreground),
          );

    if (icon == null) {
      return textWidget ?? const SizedBox.shrink();
    }

    final iconWidget = Icon(icon, size: 18, color: foreground);
    if (textWidget == null) {
      return iconWidget;
    }

    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        iconWidget,
        const SizedBox(width: NotSpacing.sm),
        Flexible(child: textWidget),
      ],
    );
  }
}
