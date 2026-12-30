import 'dart:async';

import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:material_ui/material_ui.dart';

import '../../../core/platform/native_share_service.dart';
import '../../../core/strings/app_strings.dart';
import '../../../core/theme/theme.dart';
import '../../../core/widgets/widgets.dart';
import '../../projects/data/project_model.dart';
import '../../projects/providers/projects_providers.dart';
import '../data/task_markdown_formatter.dart';
import '../data/task_model.dart';
import '../providers/tasks_providers.dart';

Future<void> showTaskActionsSheet(
  BuildContext context, {
  required Task task,
  bool isReadOnly = false,
}) {
  final hostMessenger = ScaffoldMessenger.maybeOf(context);
  final hostNavigator = Navigator.maybeOf(context, rootNavigator: true);

  return showNotBottomSheet<void>(
    context: context,
    title: task.title,
    builder: (sheetContext) {
      return _TaskActionsSheetBody(
        task: task,
        isReadOnly: isReadOnly,
        hostMessenger: hostMessenger,
        hostNavigator: hostNavigator,
      );
    },
  );
}

class _TaskActionsSheetBody extends ConsumerWidget {
  const _TaskActionsSheetBody({
    required this.task,
    required this.isReadOnly,
    this.hostMessenger,
    this.hostNavigator,
  });

  final Task task;
  final bool isReadOnly;
  final ScaffoldMessengerState? hostMessenger;
  final NavigatorState? hostNavigator;

  String _mapError(Object error) {
    if (error is StateError &&
        error.message == AppStrings.projectArchivedReadOnlyError) {
      return AppStrings.projectArchivedReadOnlyError;
    }
    return AppStrings.errorUnknown;
  }

  void _showMessage(String message) {
    if (hostMessenger != null && hostMessenger!.mounted) {
      hostMessenger!
        ..hideCurrentSnackBar()
        ..showSnackBar(
          SnackBar(
            behavior: SnackBarBehavior.floating,
            duration: NotDuration.toast,
            content: Text(message),
          ),
        );
    }
  }

  Future<void> _moveStatus(
    BuildContext context,
    WidgetRef ref,
    TaskStatus targetStatus,
  ) async {
    final controller = ref.read(tasksControllerProvider.notifier);
    final previousStatus = task.status;
    Navigator.of(context).pop();
    HapticFeedback.lightImpact();
    try {
      await controller.updateTask(taskId: task.id, status: targetStatus);
    } on Object catch (error) {
      _showMessage(_mapError(error));
      return;
    }
    if (hostMessenger == null || !hostMessenger!.mounted) {
      return;
    }
    final targetLabel = switch (targetStatus) {
      TaskStatus.todo => AppStrings.statusTodo,
      TaskStatus.doing => AppStrings.statusDoing,
      TaskStatus.done => AppStrings.statusDone,
    };
    hostMessenger!
      ..hideCurrentSnackBar()
      ..showSnackBar(
        SnackBar(
          behavior: SnackBarBehavior.floating,
          duration: NotDuration.toast,
          content: Text('${AppStrings.movedToStatus} $targetLabel'),
          action: SnackBarAction(
            label: AppStrings.undo,
            onPressed: () {
              unawaited(
                controller
                    .updateTask(taskId: task.id, status: previousStatus)
                    .catchError(
                      (Object _) => _showMessage(AppStrings.errorUnknown),
                    ),
              );
            },
          ),
        ),
      );
  }

  Future<void> _openMovePicker(BuildContext context, WidgetRef ref) async {
    final controller = ref.read(tasksControllerProvider.notifier);
    final navigatorContext = hostNavigator?.context;
    Navigator.of(context).pop();
    if (navigatorContext == null || !navigatorContext.mounted) {
      return;
    }
    await showNotBottomSheet<void>(
      context: navigatorContext,
      title: AppStrings.moveToProject,
      builder: (pickerContext) {
        return _MoveProjectPickerBody(
          task: task,
          controller: controller,
          hostMessenger: hostMessenger,
        );
      },
    );
  }

  Future<void> _duplicate(BuildContext context, WidgetRef ref) async {
    final controller = ref.read(tasksControllerProvider.notifier);
    Navigator.of(context).pop();
    try {
      await controller.duplicateTask(task.id);
    } on Object catch (error) {
      _showMessage(_mapError(error));
      return;
    }
    _showMessage(AppStrings.taskDuplicated);
  }

  String _buildTaskMarkdown(WidgetRef ref) {
    final allTasks =
        ref.read(projectTasksProvider(task.projectId)).value ?? const <Task>[];
    final subtasks = allTasks
        .where((candidate) => candidate.parentId == task.id)
        .toList();
    final allProjects =
        ref.read(projectsStreamProvider(includeArchived: true)).value ??
        const <Project>[];
    String? projectName;
    for (final project in allProjects) {
      if (project.id == task.projectId) {
        projectName = project.name;
        break;
      }
    }
    return formatTaskAsMarkdown(
      task: task,
      subtasks: subtasks,
      projectName: projectName,
    );
  }

  Future<void> _copyAsMarkdown(BuildContext context, WidgetRef ref) async {
    final markdown = _buildTaskMarkdown(ref);
    Navigator.of(context).pop();
    await Clipboard.setData(ClipboardData(text: markdown));
    _showMessage(AppStrings.taskCopiedMarkdown);
  }

  Future<void> _shareAsText(BuildContext context, WidgetRef ref) async {
    final markdown = _buildTaskMarkdown(ref);
    Navigator.of(context).pop();
    await NativeShareService.sharePlainText(
      text: markdown,
      subject: task.title,
    );
  }

  Future<void> _confirmDelete(BuildContext context, WidgetRef ref) async {
    final controller = ref.read(tasksControllerProvider.notifier);
    final navigatorContext = hostNavigator?.context;
    Navigator.of(context).pop();
    if (navigatorContext == null || !navigatorContext.mounted) {
      return;
    }
    final confirmed = await showDialog<bool>(
      context: navigatorContext,
      useRootNavigator: true,
      builder: (dialogContext) {
        return AlertDialog(
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(NotRadius.xl4),
          ),
          title: const Text(AppStrings.deleteTaskConfirmTitle),
          content: const Text(AppStrings.deleteTaskConfirmBody),
          actions: [
            NotButton(
              label: AppStrings.cancel,
              variant: NotButtonVariant.outline,
              onPressed: () => Navigator.of(dialogContext).pop(false),
            ),
            NotButton(
              label: AppStrings.delete,
              variant: NotButtonVariant.destructive,
              onPressed: () => Navigator.of(dialogContext).pop(true),
            ),
          ],
        );
      },
    );
    if (confirmed != true) {
      return;
    }
    try {
      await controller.deleteTask(task.id);
    } on Object catch (error) {
      _showMessage(_mapError(error));
      return;
    }
    _showMessage(AppStrings.taskDeleted);
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final scheme = context.colorScheme;
    final textTheme = context.textTheme;
    final projectsAsync = ref.watch(
      projectsStreamProvider(includeArchived: true),
    );
    var effectiveReadOnly = isReadOnly;
    final allProjects = projectsAsync.value ?? const <Project>[];
    for (final project in allProjects) {
      if (project.id == task.projectId) {
        effectiveReadOnly = project.archivedAt != null;
        break;
      }
    }

    if (effectiveReadOnly) {
      return Padding(
        padding: const EdgeInsets.symmetric(vertical: NotSpacing.sm),
        child: Text(
          AppStrings.projectArchivedReadOnlyError,
          style: textTheme.bodyMedium?.copyWith(color: scheme.onSurfaceVariant),
        ),
      );
    }

    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Padding(
          padding: const EdgeInsets.symmetric(
            horizontal: NotSpacing.sm,
            vertical: NotSpacing.xs,
          ),
          child: NotColorSwatchPicker(
            selectedColor: task.color,
            onSelected: (color) async {
              final controller = ref.read(tasksControllerProvider.notifier);
              Navigator.of(context).pop();
              try {
                await controller.updateTask(
                  taskId: task.id,
                  color: color,
                  clearColor: color == null && task.color != null,
                );
              } on Object catch (error) {
                _showMessage(_mapError(error));
              }
            },
          ),
        ),
        const SizedBox(height: NotSpacing.xs),
        if (task.status != TaskStatus.todo)
          _ActionRow(
            icon: LucideIcons.arrowLeft,
            label: AppStrings.moveBackStatus,
            onTap: () => _moveStatus(context, ref, task.status.previous()),
          ),
        if (task.status != TaskStatus.done)
          _ActionRow(
            icon: LucideIcons.arrowRight,
            label: AppStrings.advanceStatus,
            onTap: () => _moveStatus(context, ref, task.status.next()),
          ),
        if (task.parentId == null)
          _ActionRow(
            icon: LucideIcons.folderInput,
            label: AppStrings.moveToProject,
            onTap: () => _openMovePicker(context, ref),
          ),
        _ActionRow(
          icon: LucideIcons.fileCode2,
          label: AppStrings.copyAsMarkdown,
          onTap: () => _copyAsMarkdown(context, ref),
        ),
        _ActionRow(
          icon: LucideIcons.share2,
          label: AppStrings.shareAsText,
          onTap: () => _shareAsText(context, ref),
        ),
        _ActionRow(
          icon: LucideIcons.copy,
          label: AppStrings.duplicate,
          onTap: () => _duplicate(context, ref),
        ),
        _ActionRow(
          icon: LucideIcons.trash2,
          label: AppStrings.delete,
          color: scheme.error,
          onTap: () => _confirmDelete(context, ref),
        ),
      ],
    );
  }
}

class _MoveProjectPickerBody extends ConsumerWidget {
  const _MoveProjectPickerBody({
    required this.task,
    required this.controller,
    this.hostMessenger,
  });

  final Task task;
  final TasksController controller;
  final ScaffoldMessengerState? hostMessenger;

  String _mapError(Object error) {
    if (error is StateError &&
        error.message == AppStrings.projectArchivedReadOnlyError) {
      return AppStrings.projectArchivedReadOnlyError;
    }
    return AppStrings.errorUnknown;
  }

  void _showMessage(String message) {
    if (hostMessenger != null && hostMessenger!.mounted) {
      hostMessenger!
        ..hideCurrentSnackBar()
        ..showSnackBar(
          SnackBar(
            behavior: SnackBarBehavior.floating,
            duration: NotDuration.toast,
            content: Text(message),
          ),
        );
    }
  }

  Future<void> _moveTo(BuildContext context, Project target) async {
    final sourceProjectId = task.projectId;
    final sourceStatus = task.status;
    Navigator.of(context).pop();
    try {
      await controller.moveTask(taskId: task.id, targetProjectId: target.id);
    } on Object catch (error) {
      _showMessage(_mapError(error));
      return;
    }
    if (hostMessenger == null || !hostMessenger!.mounted) {
      return;
    }
    hostMessenger!
      ..hideCurrentSnackBar()
      ..showSnackBar(
        SnackBar(
          behavior: SnackBarBehavior.floating,
          duration: NotDuration.toast,
          content: const Text(AppStrings.taskMoved),
          action: SnackBarAction(
            label: AppStrings.undo,
            onPressed: () {
              unawaited(
                controller
                    .moveTask(
                      taskId: task.id,
                      targetProjectId: sourceProjectId,
                      status: sourceStatus,
                    )
                    .catchError(
                      (Object _) => _showMessage(AppStrings.errorUnknown),
                    ),
              );
            },
          ),
        ),
      );
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final projectsAsync = ref.watch(
      projectsStreamProvider(includeArchived: false),
    );
    final linkCounts =
        ref.watch(projectTaskLinkCountsProvider(task.projectId)).value ??
        const <String, int>{};
    final hasLinks = (linkCounts[task.id] ?? 0) > 0;
    final candidates = (projectsAsync.value ?? const <Project>[])
        .where((project) => project.id != task.projectId)
        .toList();

    if (projectsAsync.isLoading && candidates.isEmpty) {
      return const Padding(
        padding: EdgeInsets.symmetric(vertical: NotSpacing.lg),
        child: Center(child: CircularProgressIndicator()),
      );
    }

    if (projectsAsync.hasError && !projectsAsync.hasValue) {
      return Padding(
        padding: const EdgeInsets.symmetric(vertical: NotSpacing.sm),
        child: Text(
          AppStrings.errorLoadProjects,
          style: context.textTheme.bodyMedium?.copyWith(
            color: context.colorScheme.error,
          ),
        ),
      );
    }

    if (candidates.isEmpty) {
      return Padding(
        padding: const EdgeInsets.symmetric(vertical: NotSpacing.sm),
        child: Text(
          AppStrings.noOtherProjects,
          style: context.textTheme.bodyMedium?.copyWith(
            color: context.colorScheme.onSurfaceVariant,
          ),
        ),
      );
    }

    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        if (hasLinks) ...[
          Padding(
            padding: const EdgeInsets.only(bottom: NotSpacing.sm),
            child: Text(
              AppStrings.moveClearsLinksWarning,
              style: context.textTheme.bodySmall?.copyWith(
                color: context.notColors.warning,
              ),
            ),
          ),
        ],
        for (final project in candidates)
          _ActionRow(
            icon: project.isInbox
                ? LucideIcons.inbox
                : LucideIcons.folderKanban,
            label: project.name,
            onTap: () => _moveTo(context, project),
          ),
      ],
    );
  }
}

class _ActionRow extends StatelessWidget {
  const _ActionRow({
    required this.icon,
    required this.label,
    required this.onTap,
    this.color,
  });

  final IconData icon;
  final String label;
  final VoidCallback onTap;
  final Color? color;

  @override
  Widget build(BuildContext context) {
    final foreground = color ?? context.colorScheme.onSurface;
    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(NotRadius.xl2),
      child: ConstrainedBox(
        constraints: const BoxConstraints(minHeight: NotSizes.minTouchTarget),
        child: Padding(
          padding: const EdgeInsets.symmetric(
            horizontal: NotSpacing.sm,
            vertical: NotSpacing.md,
          ),
          child: Row(
            children: [
              Icon(icon, size: NotIconSize.md, color: foreground),
              const SizedBox(width: NotSpacing.md),
              Expanded(
                child: Text(
                  label,
                  style: context.textTheme.bodyLarge?.copyWith(
                    color: foreground,
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
