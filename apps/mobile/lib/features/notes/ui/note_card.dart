import 'package:flutter/services.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:material_ui/material_ui.dart';

import '../../../core/settings/swipe_actions_provider.dart';
import '../../../core/strings/app_strings.dart';
import '../../../core/theme/theme.dart';
import '../../../core/widgets/widgets.dart';
import '../data/note_model.dart';

String stripMarkdownPreview(String raw) {
  if (raw.trim().isEmpty) {
    return '';
  }
  var text = raw;
  text = text.replaceAll(RegExp(r'```[\s\S]*?```'), ' ');
  text = text.replaceAll(RegExp(r'```[\s\S]*$'), ' ');
  text = text.replaceAll(RegExp(r'!\[([^\]]*)\]\([^)]*\)'), r'$1');
  text = text.replaceAll(RegExp(r'\[([^\]]+)\]\([^)]*\)'), r'$1');
  text = text.replaceAll(RegExp(r'\[\[([^\[\]]+)\]\]'), r'$1');
  final lines = text
      .split('\n')
      .map((line) {
        var cleaned = line.trim();
        cleaned = cleaned.replaceFirst(RegExp(r'^#{1,6}\s+'), '');
        cleaned = cleaned.replaceFirst(RegExp(r'^>\s*'), '');
        cleaned = cleaned.replaceFirst(RegExp(r'^[-*+]\s+\[[ xX]\]\s+'), '');
        cleaned = cleaned.replaceFirst(RegExp(r'^[-*+]\s+'), '');
        cleaned = cleaned.replaceFirst(RegExp(r'^\d+\.\s+'), '');
        cleaned = cleaned.replaceAll(RegExp(r'^\|?\s*:?-{3,}.*$'), '');
        cleaned = cleaned.replaceAll('|', ' ');
        return cleaned.trim();
      })
      .where((line) => line.isNotEmpty)
      .join(' ');
  text = lines
      .replaceAll('**', '')
      .replaceAll('__', '')
      .replaceAll('~~', '')
      .replaceAll('`', '')
      .replaceAll(RegExp(r'(?<!\w)\*|\*(?!\w)'), '')
      .replaceAll(RegExp(r'\s+'), ' ')
      .trim();
  return text;
}

class NoteCard extends StatelessWidget {
  const NoteCard({
    super.key,
    required this.note,
    required this.onTap,
    required this.onLongPress,
    this.projectName,
    this.linkedTasksCount = 0,
    this.swipeRightAction = NoteSwipeAction.none,
    this.swipeLeftAction = NoteSwipeAction.none,
    this.onSwipeRight,
    this.onSwipeLeft,
  });

  final NoteSummary note;
  final VoidCallback onTap;
  final VoidCallback onLongPress;
  final String? projectName;
  final int linkedTasksCount;
  final NoteSwipeAction swipeRightAction;
  final NoteSwipeAction swipeLeftAction;
  final VoidCallback? onSwipeRight;
  final VoidCallback? onSwipeLeft;

  Widget _buildSwipeBackground(
    BuildContext context, {
    required NoteSwipeAction action,
    required bool isStartToEnd,
  }) {
    final scheme = context.colorScheme;
    final notColors = context.notColors;
    final (background, foreground, icon, label) = switch (action) {
      NoteSwipeAction.pin => (
        notColors.primarySoft,
        notColors.primarySoftForeground,
        note.pinnedAt != null ? LucideIcons.pinOff : LucideIcons.pin,
        note.pinnedAt != null ? AppStrings.unpin : AppStrings.pin,
      ),
      NoteSwipeAction.move => (
        notColors.warningSoft,
        notColors.warningSoftForeground,
        LucideIcons.folderInput,
        AppStrings.moveToProject,
      ),
      NoteSwipeAction.delete => (
        scheme.errorContainer,
        scheme.onErrorContainer,
        LucideIcons.trash2,
        AppStrings.delete,
      ),
      NoteSwipeAction.none => (
        Colors.transparent,
        Colors.transparent,
        LucideIcons.circle,
        '',
      ),
    };

    return Container(
      decoration: BoxDecoration(
        color: background,
        borderRadius: BorderRadius.circular(NotRadius.xl4),
      ),
      padding: const EdgeInsets.symmetric(horizontal: NotSpacing.lg),
      alignment: isStartToEnd ? Alignment.centerLeft : Alignment.centerRight,
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          if (!isStartToEnd) ...[
            Text(
              label,
              style: context.textTheme.labelLarge?.copyWith(color: foreground),
            ),
            const SizedBox(width: NotSpacing.xs),
          ],
          Icon(icon, size: NotIconSize.md, color: foreground),
          if (isStartToEnd) ...[
            const SizedBox(width: NotSpacing.xs),
            Text(
              label,
              style: context.textTheme.labelLarge?.copyWith(color: foreground),
            ),
          ],
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final scheme = context.colorScheme;
    final textTheme = context.textTheme;
    final preview = stripMarkdownPreview(note.bodyPreview);
    final hasPreview = preview.isNotEmpty;
    final hasDiagram =
        note.hasDiagram || note.bodyPreview.contains('```mermaid');
    final hasBadges =
        projectName != null ||
        note.isContext ||
        note.pinnedAt != null ||
        hasDiagram ||
        linkedTasksCount > 0 ||
        note.createdBy == 'agent';
    final tint = resolveCardColors(context, note.color);
    final isTinted = tint.background != null;
    final titleColor = tint.foreground ?? scheme.onSurface;
    final previewColor = tint.mutedForeground ?? scheme.onSurfaceVariant;

    final card = NotCard(
      size: NotCardSize.sm,
      color: tint.background,
      showShadow: !isTinted,
      borderColor: isTinted ? Colors.transparent : null,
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
                  style: textTheme.titleMedium?.copyWith(color: titleColor),
                ),
                if (hasPreview) ...[
                  const SizedBox(height: NotSpacing.xxs),
                  Text(
                    preview,
                    maxLines: 2,
                    overflow: TextOverflow.ellipsis,
                    style: textTheme.bodySmall?.copyWith(color: previewColor),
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
                      if (note.isContext)
                        const NotBadge(
                          icon: LucideIcons.bookOpen,
                          label: AppStrings.contextLabel,
                          variant: NotBadgeVariant.primarySoft,
                        ),
                      if (note.pinnedAt != null)
                        const NotBadge(
                          icon: LucideIcons.pin,
                          label: AppStrings.pinnedLabel,
                          variant: NotBadgeVariant.neutral,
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
                          label: note.createdByLabel ?? AppStrings.agentLabel,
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

    final canSwipeRight =
        swipeRightAction != NoteSwipeAction.none && onSwipeRight != null;
    final canSwipeLeft =
        swipeLeftAction != NoteSwipeAction.none && onSwipeLeft != null;
    if (!canSwipeRight && !canSwipeLeft) {
      return card;
    }

    final direction = canSwipeRight && canSwipeLeft
        ? DismissDirection.horizontal
        : (canSwipeRight
              ? DismissDirection.startToEnd
              : DismissDirection.endToStart);

    return Dismissible(
      key: ValueKey('note_swipe_${note.id}'),
      direction: direction,
      confirmDismiss: (dismissDirection) async {
        HapticFeedback.lightImpact();
        if (dismissDirection == DismissDirection.startToEnd) {
          onSwipeRight?.call();
        } else if (dismissDirection == DismissDirection.endToStart) {
          onSwipeLeft?.call();
        }
        return false;
      },
      background: canSwipeRight
          ? _buildSwipeBackground(
              context,
              action: swipeRightAction,
              isStartToEnd: true,
            )
          : const SizedBox.shrink(),
      secondaryBackground: canSwipeLeft
          ? _buildSwipeBackground(
              context,
              action: swipeLeftAction,
              isStartToEnd: false,
            )
          : const SizedBox.shrink(),
      child: card,
    );
  }
}
