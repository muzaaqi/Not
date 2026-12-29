import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:material_ui/material_ui.dart';

import '../../../core/strings/app_strings.dart';
import '../../../core/theme/theme.dart';
import '../../../core/widgets/widgets.dart';
import '../data/markdown_outline_parser.dart';

Future<MarkdownHeading?> showNoteOutlineSheet(
  BuildContext context, {
  required List<MarkdownHeading> headings,
}) {
  return showNotBottomSheet<MarkdownHeading>(
    context: context,
    title: AppStrings.noteOutlineTitle,
    builder: (sheetContext) {
      final scheme = sheetContext.colorScheme;
      final textTheme = sheetContext.textTheme;
      if (headings.isEmpty) {
        return Padding(
          padding: const EdgeInsets.symmetric(vertical: NotSpacing.lg),
          child: Text(
            AppStrings.noteOutlineEmpty,
            style: textTheme.bodyMedium?.copyWith(
              color: scheme.onSurfaceVariant,
            ),
          ),
        );
      }
      return ConstrainedBox(
        constraints: const BoxConstraints(maxHeight: 380),
        child: ListView.separated(
          shrinkWrap: true,
          itemCount: headings.length,
          separatorBuilder: (_, _) => Divider(
            height: 1,
            thickness: 1,
            color: scheme.outlineVariant.withValues(alpha: 0.6),
          ),
          itemBuilder: (context, index) {
            final heading = headings[index];
            final indent = (heading.level - 1).clamp(0, 3) * NotSpacing.md;
            return ListTile(
              minTileHeight: NotSizes.minTouchTarget,
              contentPadding: EdgeInsets.only(
                left: NotSpacing.xs + indent,
                right: NotSpacing.xs,
              ),
              leading: Icon(
                LucideIcons.hash,
                size: NotIconSize.xs,
                color: scheme.onSurfaceVariant,
              ),
              title: Text(
                heading.text,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: heading.level == 1
                    ? textTheme.titleSmall
                    : textTheme.bodyMedium,
              ),
              onTap: () => Navigator.of(sheetContext).pop(heading),
            );
          },
        ),
      );
    },
  );
}
