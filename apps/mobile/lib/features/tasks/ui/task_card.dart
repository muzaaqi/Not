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
    this.totalSubtasks = 0,
    this.doneSubtasks = 0,
    this.linkedNotesCount = 0,
    this.isReadOnly = false,
  });

  final Task task;
  final VoidCallback onTap;
  final VoidCallback onLongPress;
  final VoidCallback? onAdvance;
  final int totalSubtasks;
  final int doneSubtasks;
  final int linkedNotesCount;
  final bool isReadOnly;

  String _nextStatusLabel() {
    return switch (task.status.next()) {
      TaskStatus.todo => AppStrings.statusTodo,
      TaskStatus.doing => AppStrings.statusDoing,
      TaskStatus.done => AppStrings.statusDone,
    };
  }

  @override
  Widget build(BuildContext context) {
    final textTheme = context.textTheme;
    final notColors = context.notColors;
    final canAdvance =
        !isReadOnly && task.status != TaskStatus.done && onAdvance != null;
    final hasBadges =
        totalSubtasks > 0 || linkedNotesCount > 0 || task.createdBy == 'agent';

    final card = NotCard(
      size: NotCardSize.sm,
      onTap: onTap,
      onLongPress: onLongPress,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Expanded(
                child: Text(
                  task.title,
                  maxLines: 3,
                  overflow: TextOverflow.ellipsis,
                  style: textTheme.titleMedium,
                ),
              ),
              if (canAdvance) ...[
                const SizedBox(width: NotSpacing.xs),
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
            ],
          ),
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
    );

    if (!canAdvance) {
      return card;
    }

    final disableAnimations = MediaQuery.disableAnimationsOf(context);
    final swipeDuration = disableAnimations
        ? Duration.zero
        : NotDuration.normal;

    return Dismissible(
      key: ValueKey('task_swipe_${task.id}'),
      direction: DismissDirection.startToEnd,
      movementDuration: swipeDuration,
      resizeDuration: swipeDuration,
      confirmDismiss: (_) async {
        HapticFeedback.mediumImpact();
        onAdvance!();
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
                  _nextStatusLabel(),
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
      child: card,
    );
  }
}
