import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:material_ui/material_ui.dart';

import '../../../core/strings/app_strings.dart';
import '../../../core/theme/theme.dart';
import '../../../core/widgets/widgets.dart';
import 'markdown_text_formatter.dart';

class MarkdownToolbar extends StatelessWidget {
  const MarkdownToolbar({
    super.key,
    required this.controller,
    this.onChanged,
    this.onPickWikiLink,
    this.onPickImage,
  });

  final TextEditingController controller;
  final VoidCallback? onChanged;
  final VoidCallback? onPickWikiLink;
  final VoidCallback? onPickImage;

  void _apply(TextEditingValue Function(TextEditingValue) transform) {
    controller.value = transform(controller.value);
    onChanged?.call();
  }

  Future<void> _showDiagramPicker(BuildContext context) async {
    final selected = await showNotBottomSheet<DiagramTemplateType>(
      context: context,
      builder: (sheetContext) {
        final textTheme = sheetContext.textTheme;
        Widget option({
          required DiagramTemplateType type,
          required IconData icon,
          required String label,
        }) {
          return ListTile(
            leading: Icon(icon, size: NotIconSize.md),
            title: Text(label, style: textTheme.bodyLarge),
            minTileHeight: NotSizes.minTouchTarget,
            onTap: () => Navigator.of(sheetContext).pop(type),
          );
        }

        return Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Text(AppStrings.insertDiagram, style: textTheme.headlineSmall),
            const SizedBox(height: NotSpacing.sm),
            option(
              type: DiagramTemplateType.flowchart,
              icon: LucideIcons.gitBranch,
              label: AppStrings.diagramTemplateFlowchart,
            ),
            option(
              type: DiagramTemplateType.er,
              icon: LucideIcons.database,
              label: AppStrings.diagramTemplateEr,
            ),
            option(
              type: DiagramTemplateType.classDiagram,
              icon: LucideIcons.boxes,
              label: AppStrings.diagramTemplateClass,
            ),
            option(
              type: DiagramTemplateType.sequence,
              icon: LucideIcons.arrowLeftRight,
              label: AppStrings.diagramTemplateSequence,
            ),
          ],
        );
      },
    );
    if (selected == null) {
      return;
    }
    _apply(
      (value) => MarkdownTextFormatter.insertDiagramTemplate(value, selected),
    );
  }

  @override
  Widget build(BuildContext context) {
    final scheme = context.colorScheme;
    return DecoratedBox(
      decoration: BoxDecoration(
        color: scheme.surfaceContainerLow,
        border: Border(
          top: BorderSide(color: scheme.outlineVariant, width: NotBorder.width),
        ),
      ),
      child: SafeArea(
        top: false,
        child: SizedBox(
          height: NotSizes.minTouchTarget,
          child: SingleChildScrollView(
            scrollDirection: Axis.horizontal,
            padding: const EdgeInsets.symmetric(horizontal: NotSpacing.xs),
            child: Row(
              children: [
                NotButton(
                  variant: NotButtonVariant.icon,
                  icon: LucideIcons.heading2,
                  semanticLabel: AppStrings.toolbarHeading,
                  onPressed: () => _apply(
                    (value) =>
                        MarkdownTextFormatter.toggleLinePrefix(value, '## '),
                  ),
                ),
                NotButton(
                  variant: NotButtonVariant.icon,
                  icon: LucideIcons.bold,
                  semanticLabel: AppStrings.toolbarBold,
                  onPressed: () => _apply(
                    (value) =>
                        MarkdownTextFormatter.toggleInlineWrap(value, '**'),
                  ),
                ),
                NotButton(
                  variant: NotButtonVariant.icon,
                  icon: LucideIcons.italic,
                  semanticLabel: AppStrings.toolbarItalic,
                  onPressed: () => _apply(
                    (value) =>
                        MarkdownTextFormatter.toggleInlineWrap(value, '*'),
                  ),
                ),
                NotButton(
                  variant: NotButtonVariant.icon,
                  icon: LucideIcons.strikethrough,
                  semanticLabel: AppStrings.toolbarStrike,
                  onPressed: () => _apply(
                    (value) =>
                        MarkdownTextFormatter.toggleInlineWrap(value, '~~'),
                  ),
                ),
                NotButton(
                  variant: NotButtonVariant.icon,
                  icon: LucideIcons.list,
                  semanticLabel: AppStrings.toolbarBulletList,
                  onPressed: () => _apply(
                    (value) =>
                        MarkdownTextFormatter.toggleLinePrefix(value, '- '),
                  ),
                ),
                NotButton(
                  variant: NotButtonVariant.icon,
                  icon: LucideIcons.squareCheck,
                  semanticLabel: AppStrings.toolbarChecklist,
                  onPressed: () => _apply(
                    (value) =>
                        MarkdownTextFormatter.toggleLinePrefix(value, '- [ ] '),
                  ),
                ),
                NotButton(
                  variant: NotButtonVariant.icon,
                  icon: LucideIcons.link,
                  semanticLabel: AppStrings.toolbarLink,
                  onPressed: () => _apply(MarkdownTextFormatter.insertLink),
                ),
                if (onPickImage != null)
                  NotButton(
                    variant: NotButtonVariant.icon,
                    icon: LucideIcons.imagePlus,
                    semanticLabel: AppStrings.insertImage,
                    onPressed: onPickImage,
                  ),
                NotButton(
                  variant: NotButtonVariant.icon,
                  icon: LucideIcons.code,
                  semanticLabel: AppStrings.toolbarCode,
                  onPressed: () =>
                      _apply(MarkdownTextFormatter.insertCodeBlock),
                ),
                NotButton(
                  variant: NotButtonVariant.icon,
                  icon: LucideIcons.quote,
                  semanticLabel: AppStrings.toolbarQuote,
                  onPressed: () => _apply(
                    (value) =>
                        MarkdownTextFormatter.toggleLinePrefix(value, '> '),
                  ),
                ),
                NotButton(
                  variant: NotButtonVariant.icon,
                  icon: LucideIcons.table,
                  semanticLabel: AppStrings.toolbarTable,
                  onPressed: () => _apply(MarkdownTextFormatter.insertTable),
                ),
                NotButton(
                  variant: NotButtonVariant.icon,
                  icon: LucideIcons.braces,
                  semanticLabel: AppStrings.toolbarWikiLink,
                  onPressed: () {
                    if (onPickWikiLink != null) {
                      onPickWikiLink!();
                      return;
                    }
                    _apply(MarkdownTextFormatter.insertWikiLink);
                  },
                ),
                NotButton(
                  variant: NotButtonVariant.icon,
                  icon: LucideIcons.workflow,
                  semanticLabel: AppStrings.insertDiagram,
                  onPressed: () => _showDiagramPicker(context),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
