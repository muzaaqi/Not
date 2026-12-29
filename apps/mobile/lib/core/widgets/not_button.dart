import 'package:material_ui/material_ui.dart';

import '../theme/theme.dart';

enum NotButtonVariant {
  primary,
  secondary,
  outline,
  ghost,
  destructive,
  link,
  icon,
}

enum NotButtonSize { sm, md, lg }

class NotButton extends StatelessWidget {
  const NotButton({
    super.key,
    this.label,
    this.icon,
    this.leading,
    this.variant = NotButtonVariant.primary,
    this.size = NotButtonSize.md,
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
  final Widget? leading;
  final NotButtonVariant variant;
  final NotButtonSize size;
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
        Colors.transparent,
      ),
      NotButtonVariant.outline => (
        Colors.transparent,
        scheme.onSurface,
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
      NotButtonVariant.link => (
        Colors.transparent,
        scheme.primary,
        Colors.transparent,
      ),
      NotButtonVariant.icon => (
        Colors.transparent,
        scheme.onSurface,
        Colors.transparent,
      ),
    };

    final isBorderlessTransparent =
        variant == NotButtonVariant.ghost ||
        variant == NotButtonVariant.link ||
        variant == NotButtonVariant.icon;
    final effectiveBackground = isVisuallyDisabled
        ? (isBorderlessTransparent || variant == NotButtonVariant.outline
              ? Colors.transparent
              : scheme.surfaceContainerHighest)
        : background;
    final effectiveForeground = isVisuallyDisabled
        ? scheme.onSurfaceVariant
        : foreground;
    final effectiveBorder = isVisuallyDisabled && !isBorderlessTransparent
        ? scheme.outlineVariant
        : borderColor;

    final focusColor = variant == NotButtonVariant.primary
        ? scheme.onPrimary.withValues(alpha: 0.16)
        : scheme.primary.withValues(alpha: 0.12);

    final borderRadius = BorderRadius.circular(NotRadius.full);
    final visualHeight = switch (size) {
      NotButtonSize.sm => 32.0,
      NotButtonSize.md => 40.0,
      NotButtonSize.lg => NotSizes.minTouchTarget,
    };
    final horizontalPadding = switch (variant) {
      NotButtonVariant.icon => 0.0,
      NotButtonVariant.link => NotSpacing.sm,
      _ => switch (size) {
        NotButtonSize.sm => NotSpacing.md,
        NotButtonSize.md => NotSpacing.lg,
        NotButtonSize.lg => NotSpacing.xl,
      },
    };

    final idleContent = _buildContent(effectiveForeground, textTheme);
    final content = Stack(
      alignment: Alignment.center,
      children: [
        Opacity(opacity: isLoading ? 0 : 1, child: idleContent),
        if (isLoading)
          SizedBox(
            width: NotIconSize.md,
            height: NotIconSize.md,
            child: CircularProgressIndicator(
              strokeWidth: 2,
              valueColor: AlwaysStoppedAnimation<Color>(effectiveForeground),
            ),
          ),
      ],
    );

    Widget visualButton = Material(
      color: effectiveBackground,
      shape: RoundedRectangleBorder(
        borderRadius: borderRadius,
        side: BorderSide(color: effectiveBorder, width: NotBorder.width),
      ),
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        onTap: _isInteractive ? onPressed : null,
        focusColor: focusColor,
        borderRadius: borderRadius,
        child: ConstrainedBox(
          constraints: BoxConstraints(
            minWidth: variant == NotButtonVariant.icon
                ? visualHeight
                : NotSizes.minTouchTarget,
            minHeight: visualHeight,
          ),
          child: Padding(
            padding: EdgeInsets.symmetric(
              horizontal: horizontalPadding,
              vertical: size == NotButtonSize.sm
                  ? NotSpacing.xs
                  : NotSpacing.sm,
            ),
            child: Center(widthFactor: expand ? null : 1, child: content),
          ),
        ),
      ),
    );

    if (expand) {
      visualButton = SizedBox(width: double.infinity, child: visualButton);
    }

    final tapTarget = ConstrainedBox(
      constraints: const BoxConstraints(
        minWidth: NotSizes.minTouchTarget,
        minHeight: NotSizes.minTouchTarget,
      ),
      child: Center(widthFactor: expand ? null : 1, child: visualButton),
    );

    final effectiveLabel = semanticLabel ?? label;

    return Semantics(
      container: true,
      button: true,
      enabled: _isInteractive,
      label: effectiveLabel,
      excludeSemantics: effectiveLabel != null,
      child: tapTarget,
    );
  }

  Widget _buildContent(Color foreground, TextTheme textTheme) {
    if (variant == NotButtonVariant.icon) {
      return Icon(icon, size: NotIconSize.lg, color: foreground);
    }

    final textStyle = textTheme.labelLarge?.copyWith(
      color: foreground,
      decoration: variant == NotButtonVariant.link
          ? TextDecoration.underline
          : TextDecoration.none,
      decorationColor: foreground,
    );
    final textWidget = label == null
        ? null
        : Text(
            label!,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: textStyle,
          );

    final iconWidget =
        leading ??
        (icon == null
            ? null
            : Icon(icon, size: NotIconSize.md, color: foreground));
    if (iconWidget == null) {
      return textWidget ?? const SizedBox.shrink();
    }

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
