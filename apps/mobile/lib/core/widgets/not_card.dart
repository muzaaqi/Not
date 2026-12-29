import 'package:material_ui/material_ui.dart';

import '../theme/theme.dart';

enum NotCardSize { md, sm }

class NotCard extends StatelessWidget {
  const NotCard({
    super.key,
    required this.child,
    this.size = NotCardSize.md,
    this.padding,
    this.color,
    this.borderColor,
    this.showShadow = true,
    this.onTap,
    this.onLongPress,
    this.semanticLabel,
  });

  final Widget child;
  final NotCardSize size;
  final EdgeInsetsGeometry? padding;
  final Color? color;
  final Color? borderColor;
  final bool showShadow;
  final VoidCallback? onTap;
  final VoidCallback? onLongPress;
  final String? semanticLabel;

  @override
  Widget build(BuildContext context) {
    final scheme = context.colorScheme;
    final borderRadius = BorderRadius.circular(NotRadius.xl4);
    final hasInteraction = onTap != null || onLongPress != null;
    final effectivePadding =
        padding ??
        EdgeInsets.all(size == NotCardSize.sm ? NotSpacing.lg : NotSpacing.xl);

    final cardBody = Padding(padding: effectivePadding, child: child);

    final material = DecoratedBox(
      decoration: BoxDecoration(
        borderRadius: borderRadius,
        boxShadow: showShadow ? NotShadows.card(scheme) : null,
      ),
      child: Material(
        color: color ?? scheme.surfaceContainerLow,
        elevation: 0,
        shape: RoundedRectangleBorder(
          borderRadius: borderRadius,
          side: BorderSide(
            color: borderColor ?? NotBorder.ringColor(scheme),
            width: NotBorder.width,
          ),
        ),
        clipBehavior: Clip.antiAlias,
        child: hasInteraction
            ? InkWell(
                onTap: onTap,
                onLongPress: onLongPress,
                borderRadius: borderRadius,
                focusColor: scheme.primary.withValues(alpha: 0.08),
                child: cardBody,
              )
            : cardBody,
      ),
    );

    if (semanticLabel == null) {
      return material;
    }

    return Semantics(
      container: true,
      button: hasInteraction,
      label: semanticLabel,
      child: material,
    );
  }
}
