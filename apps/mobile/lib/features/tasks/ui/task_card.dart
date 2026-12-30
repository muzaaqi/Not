import 'package:flutter/services.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:material_ui/material_ui.dart';

import '../../../core/strings/app_strings.dart';
import '../../../core/theme/theme.dart';
import '../../../core/widgets/widgets.dart';
import '../data/task_model.dart';

class TaskCard extends StatelessWidget {
  const TaskCard({
    super.key,
    required this.task,
    required this.onTap,
    required this.onLongPress,
    this.onAdvance,
    this.onRegress,
    this.dragHandle,
    this.totalSubtasks = 0,
    this.doneSubtasks = 0,
    this.linkedNotesCount = 0,
    this.isReadOnly = false,
    this.isSelectionMode = false,
    this.isSelected = false,
  });

  final Task task;
  final VoidCallback onTap;
  final VoidCallback onLongPress;
  final VoidCallback? onAdvance;
  final VoidCallback? onRegress;
  final Widget? dragHandle;
  final int totalSubtasks;
  final int doneSubtasks;
  final int linkedNotesCount;
  final bool isReadOnly;
  final bool isSelectionMode;
  final bool isSelected;

  String _statusLabel(TaskStatus status) {
    return switch (status) {
      TaskStatus.todo => AppStrings.statusTodo,
      TaskStatus.doing => AppStrings.statusDoing,
      TaskStatus.done => AppStrings.statusDone,
    };
  }

  @override
  Widget build(BuildContext context) {
    final scheme = context.colorScheme;
    final textTheme = context.textTheme;
    final notColors = context.notColors;
    final canAdvance =
        !isReadOnly && task.status != TaskStatus.done && onAdvance != null;
    final canRegress =
        !isReadOnly && task.status != TaskStatus.todo && onRegress != null;
    final description = task.description.trim();
    final hasDescription = description.isNotEmpty;
    final hasBadges =
        totalSubtasks > 0 || linkedNotesCount > 0 || task.createdBy == 'agent';
    final tint = resolveCardColors(context, task.color);
    final isTinted = tint.background != null;
    final titleColor = tint.foreground ?? scheme.onSurface;
    final descriptionColor = tint.mutedForeground ?? scheme.onSurfaceVariant;

    final card = NotCard(
      size: NotCardSize.sm,
      color: tint.background,
      showShadow: !isTinted,
      borderColor: isSelected
          ? scheme.primary
          : (isTinted ? Colors.transparent : null),
      onTap: onTap,
      onLongPress: onLongPress,
      child: Row(
        crossAxisAlignment: hasDescription || hasBadges
            ? CrossAxisAlignment.start
            : CrossAxisAlignment.center,
        children: [
          if (isSelectionMode) ...[
            Icon(
              isSelected ? LucideIcons.circleCheck : LucideIcons.circle,
              size: NotIconSize.lg,
              color: isSelected
                  ? scheme.primary
                  : (tint.mutedForeground ?? scheme.onSurfaceVariant),
            ),
            const SizedBox(width: NotSpacing.sm),
          ] else if (dragHandle != null) ...[
            dragHandle!,
            const SizedBox(width: NotSpacing.xs),
          ],
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              mainAxisSize: MainAxisSize.min,
              children: [
                Text(
                  task.title,
                  maxLines: 3,
                  overflow: TextOverflow.ellipsis,
                  style: textTheme.titleMedium?.copyWith(color: titleColor),
                ),
                if (hasDescription) ...[
                  const SizedBox(height: NotSpacing.xxs),
                  Text(
                    description,
                    maxLines: 2,
                    overflow: TextOverflow.ellipsis,
                    style: textTheme.bodySmall?.copyWith(
                      color: descriptionColor,
                    ),
                  ),
                ],
                if (hasBadges) ...[
                  const SizedBox(height: NotSpacing.sm),
                  Wrap(
                    spacing: NotSpacing.xs,
                    runSpacing: NotSpacing.xs,
                    children: [
                      if (totalSubtasks > 0)
                        NotBadge(
                          label: '$doneSubtasks/$totalSubtasks',
                          icon: LucideIcons.listChecks,
                          variant: doneSubtasks == totalSubtasks
                              ? NotBadgeVariant.done
                              : NotBadgeVariant.neutral,
                        ),
                      if (linkedNotesCount > 0)
                        NotBadge(
                          label:
                              '$linkedNotesCount ${linkedNotesCount == 1 ? AppStrings.notesCountSingular : AppStrings.notesCountPlural}',
                          icon: LucideIcons.fileText,
                          variant: NotBadgeVariant.primarySoft,
                        ),
                      if (task.createdBy == 'agent')
                        NotBadge(
                          label:
                              task.createdByLabel ??
                              AppStrings.welcomePreviewMcpLabel,
                          icon: LucideIcons.bot,
                          variant: NotBadgeVariant.agent,
                        ),
                    ],
                  ),
                ],
              ],
            ),
          ),
          if (!isSelectionMode && (canRegress || canAdvance)) ...[
            const SizedBox(width: NotSpacing.xs),
            Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                if (canRegress)
                  NotButton(
                    variant: NotButtonVariant.icon,
                    icon: LucideIcons.arrowLeft,
                    semanticLabel: AppStrings.moveBackStatus,
                    onPressed: () {
                      HapticFeedback.lightImpact();
                      onRegress!();
                    },
                  ),
                if (canAdvance)
                  NotButton(
                    variant: NotButtonVariant.icon,
                    icon: LucideIcons.arrowRight,
                    semanticLabel: AppStrings.advanceStatus,
                    onPressed: () {
                      HapticFeedback.lightImpact();
                      onAdvance!();
                    },
                  ),
              ],
            ),
          ],
        ],
      ),
    );

    if (isSelectionMode || (!canAdvance && !canRegress)) {
      return card;
    }

    final direction = (canAdvance && canRegress)
        ? DismissDirection.horizontal
        : (canAdvance
              ? DismissDirection.startToEnd
              : DismissDirection.endToStart);

    final disableAnimations = MediaQuery.disableAnimationsOf(context);
    final swipeDuration = disableAnimations
        ? Duration.zero
        : NotDuration.normal;

    return Dismissible(
      key: ValueKey('task_swipe_${task.id}'),
      direction: direction,
      movementDuration: swipeDuration,
      resizeDuration: swipeDuration,
      confirmDismiss: (swipeDirection) async {
        HapticFeedback.mediumImpact();
        if (swipeDirection == DismissDirection.startToEnd && canAdvance) {
          onAdvance!();
        } else if (swipeDirection == DismissDirection.endToStart &&
            canRegress) {
          onRegress!();
        }
        return false;
      },
      background: DecoratedBox(
        decoration: BoxDecoration(
          color: notColors.primarySoft,
          borderRadius: BorderRadius.circular(NotRadius.xl4),
        ),
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: NotSpacing.xl),
          child: Row(
            children: [
              Icon(
                LucideIcons.arrowRight,
                size: NotIconSize.md,
                color: notColors.primarySoftForeground,
              ),
              const SizedBox(width: NotSpacing.sm),
              Flexible(
                child: Text(
                  _statusLabel(task.status.next()),
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: textTheme.labelLarge?.copyWith(
                    color: notColors.primarySoftForeground,
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
      secondaryBackground: DecoratedBox(
        decoration: BoxDecoration(
          color: scheme.surfaceContainerHighest,
          borderRadius: BorderRadius.circular(NotRadius.xl4),
        ),
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: NotSpacing.xl),
          child: Row(
            mainAxisAlignment: MainAxisAlignment.end,
            children: [
              Flexible(
                child: Text(
                  _statusLabel(task.status.previous()),
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: textTheme.labelLarge?.copyWith(
                    color: scheme.onSurface,
                  ),
                ),
              ),
              const SizedBox(width: NotSpacing.sm),
              Icon(
                LucideIcons.arrowLeft,
                size: NotIconSize.md,
                color: scheme.onSurface,
              ),
            ],
          ),
        ),
      ),
      child: card,
    );
  }
}
