import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:material_ui/material_ui.dart';
import 'package:mermaid_flutter/mermaid_flutter.dart';

import '../../../core/strings/app_strings.dart';
import '../../../core/theme/theme.dart';
import '../../../core/widgets/widgets.dart';

Future<void> _openFullscreenDiagram(
  BuildContext context, {
  required String source,
}) {
  final scheme = context.colorScheme;
  return showDialog<void>(
    context: context,
    useRootNavigator: true,
    barrierColor: scheme.scrim.withValues(alpha: 0.94),
    builder: (dialogContext) {
      return Dialog.fullscreen(
        backgroundColor: scheme.surface,
        child: Stack(
          children: [
            Positioned.fill(
              child: MermaidView(
                source: source,
                theme: scheme.brightness == Brightness.dark
                    ? MermaidTheme.darkTheme
                    : MermaidTheme.defaultTheme,
                backgroundColor: scheme.surface,
                keepLastGoodSceneOnError: false,
                showControls: true,
                allowFullscreen: false,
                errorBuilder: (errorContext, error) => Center(
                  child: SingleChildScrollView(
                    padding: const EdgeInsets.all(NotSpacing.lg),
                    child: Text(
                      error.toString(),
                      style: errorContext.textTheme.bodySmall?.copyWith(
                        color: errorContext.colorScheme.onSurfaceVariant,
                      ),
                    ),
                  ),
                ),
              ),
            ),
            SafeArea(
              child: Align(
                alignment: Alignment.topRight,
                child: Padding(
                  padding: const EdgeInsets.all(NotSpacing.sm),
                  child: SizedBox(
                    width: NotSizes.minTouchTarget,
                    height: NotSizes.minTouchTarget,
                    child: DecoratedBox(
                      decoration: BoxDecoration(
                        color: scheme.surfaceContainerHigh.withValues(
                          alpha: 0.9,
                        ),
                        shape: BoxShape.circle,
                        border: Border.all(
                          color: scheme.outlineVariant.withValues(alpha: 0.6),
                          width: NotBorder.width,
                        ),
                      ),
                      child: NotButton(
                        variant: NotButtonVariant.icon,
                        icon: LucideIcons.x,
                        semanticLabel: AppStrings.closeImageViewerLabel,
                        onPressed: () => Navigator.of(dialogContext).pop(),
                      ),
                    ),
                  ),
                ),
              ),
            ),
          ],
        ),
      );
    },
  );
}

class DiagramView extends StatelessWidget {
  const DiagramView({
    super.key,
    required this.source,
    this.height = 280,
    this.showControls = false,
    this.allowFullscreen = true,
  });

  final String source;
  final double height;
  final bool showControls;
  final bool allowFullscreen;

  @override
  Widget build(BuildContext context) {
    final scheme = context.colorScheme;
    final textTheme = context.textTheme;
    final trimmed = source.trim();

    return SizedBox(
      height: height,
      width: double.infinity,
      child: LayoutBuilder(
        builder: (context, constraints) {
          final fallbackWidth = constraints.hasBoundedWidth
              ? constraints.maxWidth
              : 320.0;
          return DecoratedBox(
            decoration: BoxDecoration(
              color: scheme.surfaceContainerLow,
              borderRadius: BorderRadius.circular(NotRadius.xl2),
              border: Border.all(
                color: scheme.outlineVariant,
                width: NotBorder.width,
              ),
            ),
            child: ClipRRect(
              borderRadius: BorderRadius.circular(NotRadius.xl2),
              child: Stack(
                children: [
                  Positioned.fill(
                    child: MermaidView(
                      source: trimmed,
                      theme: scheme.brightness == Brightness.dark
                          ? MermaidTheme.darkTheme
                          : MermaidTheme.defaultTheme,
                      backgroundColor: scheme.surfaceContainerLow,
                      keepLastGoodSceneOnError: false,
                      showControls: showControls,
                      allowFullscreen: false,
                      errorBuilder: (errorContext, error) {
                        return SizedBox(
                          width: fallbackWidth,
                          child: SingleChildScrollView(
                            padding: const EdgeInsets.all(NotSpacing.md),
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              mainAxisSize: MainAxisSize.min,
                              children: [
                                const NotBadge(
                                  icon: LucideIcons.triangleAlert,
                                  label: AppStrings.diagramRenderError,
                                  variant: NotBadgeVariant.destructive,
                                ),
                                const SizedBox(height: NotSpacing.xs),
                                Text(
                                  error.toString(),
                                  maxLines: 3,
                                  overflow: TextOverflow.ellipsis,
                                  style: textTheme.bodySmall?.copyWith(
                                    color: scheme.onSurfaceVariant,
                                  ),
                                ),
                                const SizedBox(height: NotSpacing.sm),
                                Container(
                                  width: double.infinity,
                                  padding: const EdgeInsets.all(NotSpacing.sm),
                                  decoration: BoxDecoration(
                                    color: scheme.surfaceContainerHighest,
                                    borderRadius: BorderRadius.circular(
                                      NotRadius.lg,
                                    ),
                                  ),
                                  child: SelectableText(
                                    trimmed,
                                    style: NotTypography.monoStyle(
                                      textTheme.bodySmall,
                                      color: scheme.onSurface,
                                    ),
                                  ),
                                ),
                              ],
                            ),
                          ),
                        );
                      },
                    ),
                  ),
                  if (allowFullscreen)
                    Positioned(
                      top: NotSpacing.xs,
                      right: NotSpacing.xs,
                      child: DecoratedBox(
                        decoration: BoxDecoration(
                          color: scheme.surfaceContainerHigh.withValues(
                            alpha: 0.85,
                          ),
                          borderRadius: BorderRadius.circular(NotRadius.full),
                          border: Border.all(
                            color: scheme.outlineVariant.withValues(alpha: 0.6),
                            width: NotBorder.width,
                          ),
                        ),
                        child: NotButton(
                          variant: NotButtonVariant.icon,
                          icon: LucideIcons.maximize2,
                          semanticLabel: AppStrings.diagramBadgeLabel,
                          onPressed: () =>
                              _openFullscreenDiagram(context, source: trimmed),
                        ),
                      ),
                    ),
                ],
              ),
            ),
          );
        },
      ),
    );
  }
}
