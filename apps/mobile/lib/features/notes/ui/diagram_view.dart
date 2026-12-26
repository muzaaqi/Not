import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:material_ui/material_ui.dart';
import 'package:mermaid_flutter/mermaid_flutter.dart';

import '../../../core/strings/app_strings.dart';
import '../../../core/theme/theme.dart';
import '../../../core/widgets/widgets.dart';

class DiagramView extends StatelessWidget {
  const DiagramView({
    super.key,
    required this.source,
    this.height = 280,
    this.showControls = true,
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
              child: MermaidView(
                source: trimmed,
                theme: scheme.brightness == Brightness.dark
                    ? MermaidTheme.darkTheme
                    : MermaidTheme.defaultTheme,
                backgroundColor: scheme.surfaceContainerLow,
                keepLastGoodSceneOnError: false,
                showControls: showControls,
                allowFullscreen: allowFullscreen,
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
                              borderRadius: BorderRadius.circular(NotRadius.lg),
                            ),
                            child: SelectableText(
                              trimmed,
                              style: textTheme.bodySmall?.copyWith(
                                fontFamily: 'monospace',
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
          );
        },
      ),
    );
  }
}
