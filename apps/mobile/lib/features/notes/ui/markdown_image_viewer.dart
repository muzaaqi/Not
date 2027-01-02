import 'dart:typed_data';

import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:material_ui/material_ui.dart';

import '../../../core/strings/app_strings.dart';
import '../../../core/theme/theme.dart';
import '../../../core/widgets/widgets.dart';

Future<void> showMarkdownImageViewer(
  BuildContext context, {
  required Uint8List bytes,
  required String altLabel,
}) {
  return showDialog<void>(
    context: context,
    useRootNavigator: true,
    barrierColor: context.colorScheme.scrim.withValues(alpha: 0.92),
    builder: (dialogContext) {
      return Dialog.fullscreen(
        backgroundColor: Colors.transparent,
        child: Stack(
          children: [
            Positioned.fill(
              child: InteractiveViewer(
                minScale: 0.8,
                maxScale: 4.0,
                child: Center(
                  child: Image.memory(
                    bytes,
                    cacheWidth: 2048,
                    fit: BoxFit.contain,
                    semanticLabel: altLabel,
                    errorBuilder: (errorContext, _, _) => Text(
                      '[$altLabel]',
                      style: errorContext.textTheme.bodyMedium?.copyWith(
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
                  child: NotButton(
                    variant: NotButtonVariant.icon,
                    icon: LucideIcons.x,
                    semanticLabel: AppStrings.closeImageViewerLabel,
                    onPressed: () => Navigator.of(dialogContext).pop(),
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
