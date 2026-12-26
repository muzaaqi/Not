import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:material_ui/material_ui.dart';

import '../../../core/strings/app_strings.dart';
import '../../../core/theme/theme.dart';
import '../../../core/widgets/widgets.dart';
import '../data/task_model.dart';
import '../providers/tasks_providers.dart';

Future<void> showTaskDetailSheet(
  BuildContext context, {
  required String projectId,
  required String taskId,
  bool isReadOnly = false,
}) {
  return showNotBottomSheet<void>(
    context: context,
    builder: (sheetContext) {
      return _TaskDetailSheetBody(
        projectId: projectId,
        taskId: taskId,
        isReadOnly: isReadOnly,
      );
    },
  );
}

class _TaskDetailSheetBody extends ConsumerStatefulWidget {
  const _TaskDetailSheetBody({
    required this.projectId,
    required this.taskId,
    required this.isReadOnly,
  });

  final String projectId;
  final String taskId;
  final bool isReadOnly;

  @override
  ConsumerState<_TaskDetailSheetBody> createState() =>
      _TaskDetailSheetBodyState();
}

class _TaskDetailSheetBodyState extends ConsumerState<_TaskDetailSheetBody> {
  final TextEditingController _titleController = TextEditingController();
  final TextEditingController _descriptionController = TextEditingController();
  final TextEditingController _subtaskController = TextEditingController();

  bool _initialized = false;
  bool _isSaving = false;
  bool _isAddingSubtask = false;
  String? _titleError;
  String? _saveError;

  @override
  void dispose() {
    _titleController.dispose();
    _descriptionController.dispose();
    _subtaskController.dispose();
    super.dispose();
  }

  void _syncInitialFields(Task task) {
    if (_initialized) {
      return;
    }
    _titleController.text = task.title;
    _descriptionController.text = task.description;
    _initialized = true;
  }

  Future<void> _updateStatus(Task task, TaskStatus nextStatus) async {
    if (widget.isReadOnly || task.status == nextStatus) {
      return;
    }
    HapticFeedback.selectionClick();
    try {
      await ref
          .read(tasksControllerProvider.notifier)
          .updateTask(taskId: task.id, status: nextStatus);
    } on Object {
      if (mounted) {
        setState(() => _saveError = AppStrings.errorUnknown);
      }
    }
  }

  Future<void> _saveDetails(Task task) async {
    if (widget.isReadOnly || _isSaving) {
      return;
    }
    final trimmedTitle = _titleController.text.trim();
    if (trimmedTitle.isEmpty) {
      setState(() => _titleError = AppStrings.taskTitleRequired);
      return;
    }

    setState(() {
      _titleError = null;
      _saveError = null;
      _isSaving = true;
    });

    try {
      await ref
          .read(tasksControllerProvider.notifier)
          .updateTask(
            taskId: task.id,
            title: trimmedTitle,
            description: _descriptionController.text.trim(),
          );
      if (!mounted) {
        return;
      }
      Navigator.of(context).pop();
    } on Object {
      if (!mounted) {
        return;
      }
      setState(() {
        _saveError = AppStrings.errorUnknown;
        _isSaving = false;
      });
    }
  }

  Future<void> _addSubtask(Task parentTask) async {
    if (widget.isReadOnly || _isAddingSubtask) {
      return;
    }
    final trimmed = _subtaskController.text.trim();
    if (trimmed.isEmpty) {
      return;
    }
    setState(() => _isAddingSubtask = true);
    try {
      await ref
          .read(tasksControllerProvider.notifier)
          .createTask(
            projectId: widget.projectId,
            parentId: parentTask.id,
            title: trimmed,
          );
      if (!mounted) {
        return;
      }
      _subtaskController.clear();
    } on Object {
      if (mounted) {
        setState(() => _saveError = AppStrings.errorUnknown);
      }
    } finally {
      if (mounted) {
        setState(() => _isAddingSubtask = false);
      }
    }
  }

  Future<void> _toggleSubtask(Task subtask) async {
    if (widget.isReadOnly) {
      return;
    }
    HapticFeedback.selectionClick();
    final nextStatus = subtask.status == TaskStatus.done
        ? TaskStatus.todo
        : TaskStatus.done;
    try {
      await ref
          .read(tasksControllerProvider.notifier)
          .updateTask(taskId: subtask.id, status: nextStatus);
    } on Object {
      if (mounted) {
        setState(() => _saveError = AppStrings.errorUnknown);
      }
    }
  }

  Future<void> _deleteSubtask(Task subtask) async {
    if (widget.isReadOnly) {
      return;
    }
    try {
      await ref.read(tasksControllerProvider.notifier).deleteTask(subtask.id);
    } on Object {
      if (mounted) {
        setState(() => _saveError = AppStrings.errorUnknown);
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final scheme = context.colorScheme;
    final textTheme = context.textTheme;
    final tasksAsync = ref.watch(projectTasksProvider(widget.projectId));

    if (tasksAsync.isLoading && !tasksAsync.hasValue) {
      return const Padding(
        padding: EdgeInsets.symmetric(vertical: NotSpacing.xl),
        child: Center(child: CircularProgressIndicator()),
      );
    }

    final allTasks = tasksAsync.value ?? const <Task>[];
    Task? task;
    for (final candidate in allTasks) {
      if (candidate.id == widget.taskId) {
        task = candidate;
        break;
      }
    }

    if (task == null) {
      return Padding(
        padding: const EdgeInsets.symmetric(vertical: NotSpacing.lg),
        child: Text(
          AppStrings.errorNotFound,
          style: textTheme.bodyMedium?.copyWith(color: scheme.onSurfaceVariant),
        ),
      );
    }

    final currentTask = task;
    _syncInitialFields(currentTask);

    final subtasks = allTasks
        .where((candidate) => candidate.parentId == currentTask.id)
        .toList();
    final doneSubtasks = subtasks
        .where((subtask) => subtask.status == TaskStatus.done)
        .length;
    final progress = subtasks.isEmpty ? 0.0 : doneSubtasks / subtasks.length;

    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        if (currentTask.createdBy == 'agent') ...[
          Align(
            alignment: Alignment.centerLeft,
            child: NotBadge(
              label:
                  currentTask.createdByLabel ??
                  AppStrings.welcomePreviewMcpLabel,
              icon: LucideIcons.bot,
              variant: NotBadgeVariant.agent,
            ),
          ),
          const SizedBox(height: NotSpacing.md),
        ],
        if (widget.isReadOnly) ...[
          Text(
            AppStrings.projectArchivedReadOnlyError,
            style: textTheme.bodySmall?.copyWith(
              color: scheme.onSurfaceVariant,
            ),
          ),
          const SizedBox(height: NotSpacing.md),
        ],
        NotSegmentedControl<TaskStatus>(
          selected: currentTask.status,
          onChanged: (nextStatus) => _updateStatus(currentTask, nextStatus),
          segments: const [
            NotSegment<TaskStatus>(
              value: TaskStatus.todo,
              label: AppStrings.statusTodo,
            ),
            NotSegment<TaskStatus>(
              value: TaskStatus.doing,
              label: AppStrings.statusDoing,
            ),
            NotSegment<TaskStatus>(
              value: TaskStatus.done,
              label: AppStrings.statusDone,
            ),
          ],
        ),
        const SizedBox(height: NotSpacing.lg),
        NotInput(
          label: AppStrings.taskTitleLabel,
          controller: _titleController,
          enabled: !widget.isReadOnly,
          errorText: _titleError,
          textInputAction: TextInputAction.next,
          onChanged: (_) {
            if (_titleError != null) {
              setState(() => _titleError = null);
            }
          },
        ),
        const SizedBox(height: NotSpacing.md),
        NotInput(
          label: AppStrings.descriptionLabel,
          controller: _descriptionController,
          hintText: AppStrings.descriptionHint,
          enabled: !widget.isReadOnly,
          maxLines: 3,
        ),
        if (_saveError != null) ...[
          const SizedBox(height: NotSpacing.sm),
          Text(
            _saveError!,
            style: textTheme.bodySmall?.copyWith(color: scheme.error),
          ),
        ],
        if (!widget.isReadOnly) ...[
          const SizedBox(height: NotSpacing.md),
          Align(
            alignment: Alignment.centerRight,
            child: NotButton(
              label: AppStrings.save,
              isLoading: _isSaving,
              onPressed: () => _saveDetails(currentTask),
            ),
          ),
        ],
        if (currentTask.parentId == null) ...[
          const SizedBox(height: NotSpacing.xl),
          Row(
            children: [
              Expanded(
                child: Text(
                  AppStrings.subtasksLabel,
                  style: textTheme.labelLarge,
                ),
              ),
              if (subtasks.isNotEmpty)
                Text(
                  '$doneSubtasks/${subtasks.length}',
                  style: textTheme.bodySmall?.copyWith(
                    color: scheme.onSurfaceVariant,
                    fontFeatures: const [FontFeature.tabularFigures()],
                  ),
                ),
            ],
          ),
          if (subtasks.isNotEmpty) ...[
            const SizedBox(height: NotSpacing.sm),
            NotProgressBar(
              value: progress,
              semanticLabel: AppStrings.subtasksLabel,
            ),
            const SizedBox(height: NotSpacing.sm),
            for (final subtask in subtasks)
              Row(
                children: [
                  SizedBox(
                    width: NotSizes.minTouchTarget,
                    height: NotSizes.minTouchTarget,
                    child: Checkbox(
                      value: subtask.status == TaskStatus.done,
                      onChanged: widget.isReadOnly
                          ? null
                          : (_) => _toggleSubtask(subtask),
                    ),
                  ),
                  Expanded(
                    child: Text(
                      subtask.title,
                      style: textTheme.bodyMedium?.copyWith(
                        decoration: subtask.status == TaskStatus.done
                            ? TextDecoration.lineThrough
                            : TextDecoration.none,
                        color: subtask.status == TaskStatus.done
                            ? scheme.onSurfaceVariant
                            : scheme.onSurface,
                      ),
                    ),
                  ),
                  if (!widget.isReadOnly)
                    NotButton(
                      variant: NotButtonVariant.icon,
                      icon: LucideIcons.x,
                      semanticLabel: AppStrings.removeSubtaskLabel,
                      onPressed: () => _deleteSubtask(subtask),
                    ),
                ],
              ),
          ],
          if (!widget.isReadOnly) ...[
            const SizedBox(height: NotSpacing.sm),
            Row(
              crossAxisAlignment: CrossAxisAlignment.end,
              children: [
                Expanded(
                  child: NotInput(
                    label: AppStrings.addSubtask,
                    controller: _subtaskController,
                    hintText: AppStrings.addSubtaskHint,
                    textInputAction: TextInputAction.done,
                    onSubmitted: (_) => _addSubtask(currentTask),
                  ),
                ),
                const SizedBox(width: NotSpacing.sm),
                NotButton(
                  variant: NotButtonVariant.secondary,
                  icon: LucideIcons.plus,
                  semanticLabel: AppStrings.addSubtask,
                  isLoading: _isAddingSubtask,
                  onPressed: () => _addSubtask(currentTask),
                ),
              ],
            ),
          ],
        ],
        const SizedBox(height: NotSpacing.xl),
        Row(
          children: [
            Icon(
              LucideIcons.link2,
              size: NotIconSize.sm,
              color: scheme.onSurfaceVariant,
            ),
            const SizedBox(width: NotSpacing.xs),
            Text(AppStrings.linkedNotesLabel, style: textTheme.labelLarge),
          ],
        ),
        const SizedBox(height: NotSpacing.xs),
        Text(AppStrings.linkedNotesPlaceholder, style: textTheme.bodySmall),
      ],
    );
  }
}
