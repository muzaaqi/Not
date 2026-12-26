import 'package:material_ui/material_ui.dart';

import '../theme/theme.dart';

class NotProgressBar extends StatelessWidget {
  const NotProgressBar({
    super.key,
    required this.value,
    this.label,
    this.showValue = false,
    this.semanticLabel,
  });

  final double value;
  final String? label;
  final bool showValue;
  final String? semanticLabel;

  @override
  Widget build(BuildContext context) {
    final scheme = context.colorScheme;
    final textTheme = context.textTheme;
    final clamped = value.clamp(0.0, 1.0);
    final percent = (clamped * 100).round();
    final disableAnimations = MediaQuery.disableAnimationsOf(context);
    final duration = disableAnimations ? Duration.zero : NotDuration.normal;

    final track = ClipRRect(
      borderRadius: BorderRadius.circular(NotRadius.full),
      child: Container(
        height: NotSizes.progressBarHeight,
        width: double.infinity,
        color: scheme.surfaceContainerHighest,
        alignment: Alignment.centerLeft,
        child: AnimatedFractionallySizedBox(
          duration: duration,
          curve: NotCurves.standard,
          widthFactor: clamped,
          heightFactor: 1,
          child: ColoredBox(color: scheme.primary),
        ),
      ),
    );

    final hasHeader = label != null || showValue;

    return Semantics(
      label: semanticLabel ?? label,
      value: '$percent%',
      child: hasHeader
          ? Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Row(
                  children: [
                    if (label != null)
                      Expanded(
                        child: ExcludeSemantics(
                          child: Text(
                            label!,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: textTheme.labelLarge,
                          ),
                        ),
                      )
                    else
                      const Spacer(),
                    if (showValue)
                      ExcludeSemantics(
                        child: Text(
                          '$percent%',
                          style: textTheme.bodySmall?.copyWith(
                            color: scheme.onSurfaceVariant,
                            fontFeatures: const [FontFeature.tabularFigures()],
                          ),
                        ),
                      ),
                  ],
                ),
                const SizedBox(height: NotSpacing.md),
                track,
              ],
            )
          : track,
    );
  }
}
