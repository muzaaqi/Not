import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:material_ui/material_ui.dart';

import '../../../core/strings/app_strings.dart';
import '../../../core/theme/theme.dart';
import '../../../core/widgets/widgets.dart';
import '../data/note_model.dart';

class NoteCard extends StatelessWidget {
  const NoteCard({
    super.key,
    required this.note,
    required this.onTap,
    required this.onLongPress,
    this.projectName,
    this.linkedTasksCount = 0,
  });

  final NoteSummary note;
  final VoidCallback onTap;
  final VoidCallback onLongPress;
  final String? projectName;
  final int linkedTasksCount;

  @override
  Widget build(BuildContext context) {
    final scheme = context.colorScheme;
    final textTheme = context.textTheme;
    final preview = note.bodyPreview.trim();
    final hasPreview = preview.isNotEmpty;
    final hasDiagram = note.bodyPreview.contains('```mermaid');
    final hasBadges =
        projectName != null ||
        note.pinnedAt != null ||
        hasDiagram ||
        linkedTasksCount > 0 ||
        note.createdBy == 'agent';

    return NotCard(
      size: NotCardSize.sm,
      onTap: onTap,
      onLongPress: onLongPress,
      child: Row(
        crossAxisAlignment: hasPreview || hasBadges
            ? CrossAxisAlignment.start
            : CrossAxisAlignment.center,
        children: [
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              mainAxisSize: MainAxisSize.min,
              children: [
                Text(
                  note.title.isEmpty ? AppStrings.untitledNote : note.title,
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                  style: textTheme.titleMedium,
                ),
                if (hasPreview) ...[
                  const SizedBox(height: NotSpacing.xxs),
                  Text(
                    preview,
                    maxLines: 2,
                    overflow: TextOverflow.ellipsis,
                    style: textTheme.bodySmall?.copyWith(
                      color: scheme.onSurfaceVariant,
                    ),
                  ),
                ],
                if (hasBadges) ...[
                  const SizedBox(height: NotSpacing.sm),
                  Wrap(
                    spacing: NotSpacing.xs,
                    runSpacing: NotSpacing.xs,
                    children: [
                      if (projectName != null)
                        NotBadge(
                          icon: LucideIcons.folderKanban,
                          label: projectName!,
                          variant: NotBadgeVariant.outline,
                        ),
                      if (note.pinnedAt != null)
                        const NotBadge(
                          icon: LucideIcons.pin,
                          label: AppStrings.pinnedLabel,
                          variant: NotBadgeVariant.primarySoft,
                        ),
                      if (hasDiagram)
                        const NotBadge(
                          icon: LucideIcons.workflow,
                          label: AppStrings.diagramBadgeLabel,
                          variant: NotBadgeVariant.doing,
                        ),
                      if (linkedTasksCount > 0)
                        NotBadge(
                          icon: LucideIcons.link2,
                          label:
                              '$linkedTasksCount ${linkedTasksCount == 1 ? AppStrings.tasksCountSingular : AppStrings.tasksCountPlural}',
                          variant: NotBadgeVariant.neutral,
                        ),
                      if (note.createdBy == 'agent')
                        NotBadge(
                          icon: LucideIcons.bot,
                          label: note.createdByLabel ?? 'Agent',
                          variant: NotBadgeVariant.agent,
                        ),
                    ],
                  ),
                ],
              ],
            ),
          ),
          NotButton(
            variant: NotButtonVariant.icon,
            icon: LucideIcons.ellipsisVertical,
            semanticLabel: AppStrings.noteActionsLabel,
            onPressed: onLongPress,
          ),
        ],
      ),
    );
  }
}
