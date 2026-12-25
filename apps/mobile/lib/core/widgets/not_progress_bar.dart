import 'package:material_ui/material_ui.dart';

import '../theme/theme.dart';

class NotProgressBar extends StatelessWidget {
  const NotProgressBar({super.key, required this.value, this.semanticLabel});

  final double value;
  final String? semanticLabel;

  @override
  Widget build(BuildContext context) {
    final scheme = context.colorScheme;
    final clamped = value.clamp(0.0, 1.0);
    final percent = (clamped * 100).round();
    final disableAnimations = MediaQuery.disableAnimationsOf(context);
    final duration = disableAnimations ? Duration.zero : NotDuration.normal;

    return Semantics(
      label: semanticLabel,
      value: '$percent%',
      child: ClipRRect(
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
      ),
    );
  }
}
