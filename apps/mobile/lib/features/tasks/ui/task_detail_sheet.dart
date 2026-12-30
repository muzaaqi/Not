import 'dart:async';

import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:material_ui/material_ui.dart';

import '../../../core/router/app_routes.dart';
import '../../../core/strings/app_strings.dart';
import '../../../core/theme/theme.dart';
import '../../../core/widgets/widgets.dart';
import '../../notes/data/note_model.dart';
import '../../notes/providers/notes_providers.dart';
import '../../projects/data/project_model.dart';
import '../../projects/providers/projects_providers.dart';
import '../../home/data/recent_items_store.dart';
import '../data/bullet_list_parser.dart';
import '../data/task_model.dart';
import '../providers/tasks_providers.dart';
import 'task_actions_sheet.dart';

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
  static const Duration _autoSaveDelay = Duration(milliseconds: 400);

  final TextEditingController _titleController = TextEditingController();
  final TextEditingController _descriptionController = TextEditingController();
  final TextEditingController _subtaskController = TextEditingController();
  final FocusNode _subtaskFocusNode = FocusNode();

  TasksController? _tasksController;
  Timer? _debounceTimer;
  String _lastSavedTitle = '';
  String _lastSavedDescription = '';
  List<String> _pendingBulletSubtasks = const <String>[];
  bool _initialized = false;
  bool _effectiveReadOnly = false;
  bool _hasPendingChanges = false;
  bool _isSaving = false;
  bool _showSaved = false;
  bool _isAddingSubtask = false;
  String? _titleError;
  String? _saveError;

  @override
  void dispose() {
    _debounceTimer?.cancel();
    _flushPendingSaveOnDispose();
    _titleController.dispose();
    _descriptionController.dispose();
    _subtaskFocusNode.dispose();
    _subtaskController.dispose();
    super.dispose();
  }

  void _flushPendingSaveOnDispose() {
    if (!_hasPendingChanges || _effectiveReadOnly || _tasksController == null) {
      return;
    }
    final trimmedTitle = _titleController.text.trim();
    final trimmedDescription = _descriptionController.text.trim();
    if (trimmedTitle.isEmpty) {
      return;
    }
    if (trimmedTitle == _lastSavedTitle &&
        trimmedDescription == _lastSavedDescription) {
      return;
    }
    unawaited(
      _tasksController!
          .updateTask(
            taskId: widget.taskId,
            title: trimmedTitle,
            description: trimmedDescription,
          )
          .catchError((Object _) {}),
    );
  }

  String _mapError(Object error) {
    if (error is StateError &&
        error.message == AppStrings.projectArchivedReadOnlyError) {
      return AppStrings.projectArchivedReadOnlyError;
    }
    return AppStrings.errorUnknown;
  }

  void _syncInitialFields(Task task) {
    if (_initialized) {
      return;
    }
    _titleController.text = task.title;
    _descriptionController.text = task.description;
    _lastSavedTitle = task.title.trim();
    _lastSavedDescription = task.description.trim();
    _initialized = true;
    unawaited(
      RecentItemsStore().record(
        RecentItem(
          type: RecentEntityType.task,
          id: task.id,
          projectId: task.projectId,
          title: task.title,
          openedAt: DateTime.now().toUtc(),
        ),
      ),
    );
  }

  void _scheduleAutoSave() {
    if (_effectiveReadOnly) {
      return;
    }
    final trimmedTitle = _titleController.text.trim();
    if (trimmedTitle.isEmpty) {
      _debounceTimer?.cancel();
      setState(() {
        _titleError = AppStrings.taskTitleRequired;
        _hasPendingChanges = false;
        _showSaved = false;
      });
      return;
    }
    final trimmedDescription = _descriptionController.text.trim();
    if (trimmedTitle == _lastSavedTitle &&
        trimmedDescription == _lastSavedDescription) {
      _debounceTimer?.cancel();
      setState(() {
        _titleError = null;
        _hasPendingChanges = false;
      });
      return;
    }

    setState(() {
      _titleError = null;
      _saveError = null;
      _hasPendingChanges = true;
      _showSaved = false;
    });

    _debounceTimer?.cancel();
    _debounceTimer = Timer(_autoSaveDelay, () {
      unawaited(_persistDetails());
    });
  }

  Future<void> _persistDetails() async {
    if (!mounted || _effectiveReadOnly || _isSaving) {
      return;
    }
    final trimmedTitle = _titleController.text.trim();
    final trimmedDescription = _descriptionController.text.trim();
    if (trimmedTitle.isEmpty) {
      setState(() => _titleError = AppStrings.taskTitleRequired);
      return;
    }
    if (trimmedTitle == _lastSavedTitle &&
        trimmedDescription == _lastSavedDescription) {
      setState(() => _hasPendingChanges = false);
      return;
    }

    setState(() {
      _isSaving = true;
      _saveError = null;
    });

    try {
      await ref
          .read(tasksControllerProvider.notifier)
          .updateTask(
            taskId: widget.taskId,
            title: trimmedTitle,
            description: trimmedDescription,
          );
      _lastSavedTitle = trimmedTitle;
      _lastSavedDescription = trimmedDescription;
      if (!mounted) {
        return;
      }
      final stillMatches =
          _titleController.text.trim() == _lastSavedTitle &&
          _descriptionController.text.trim() == _lastSavedDescription;
      setState(() {
        _hasPendingChanges = !stillMatches;
        _showSaved = stillMatches;
      });
    } on Object catch (error) {
      if (!mounted) {
        return;
      }
      setState(() => _saveError = _mapError(error));
    } finally {
      if (mounted) {
        setState(() => _isSaving = false);
      }
    }
  }

  Future<void> _updateStatus(
    Task task,
    TaskStatus nextStatus, {
    required bool isReadOnly,
  }) async {
    if (isReadOnly || task.status == nextStatus) {
      return;
    }
    HapticFeedback.selectionClick();
    try {
      await ref
          .read(tasksControllerProvider.notifier)
          .updateTask(taskId: task.id, status: nextStatus);
    } on Object catch (error) {
      if (mounted) {
        setState(() => _saveError = _mapError(error));
      }
    }
  }

  Future<void> _addSubtask(Task parentTask, {required bool isReadOnly}) async {
    if (isReadOnly || _isAddingSubtask) {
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
      if (_subtaskController.text.trim() == trimmed) {
        _subtaskController.clear();
        _pendingBulletSubtasks = const <String>[];
      }
      _subtaskFocusNode.requestFocus();
    } on Object catch (error) {
      if (mounted) {
        setState(() => _saveError = _mapError(error));
      }
    } finally {
      if (mounted) {
        setState(() => _isAddingSubtask = false);
      }
    }
  }

  Future<void> _addPendingBulletSubtasks(
    Task parentTask, {
    required bool isReadOnly,
  }) async {
    if (isReadOnly || _isAddingSubtask || _pendingBulletSubtasks.isEmpty) {
      return;
    }
    final batch = List<String>.from(_pendingBulletSubtasks);
    setState(() => _isAddingSubtask = true);
    try {
      final controller = ref.read(tasksControllerProvider.notifier);
      for (final title in batch) {
        await controller.createTask(
          projectId: widget.projectId,
          parentId: parentTask.id,
          title: title,
        );
      }
      if (!mounted) {
        return;
      }
      setState(() {
        _pendingBulletSubtasks = const <String>[];
        _subtaskController.clear();
      });
      _subtaskFocusNode.requestFocus();
    } on Object catch (error) {
      if (mounted) {
        setState(() => _saveError = _mapError(error));
      }
    } finally {
      if (mounted) {
        setState(() => _isAddingSubtask = false);
      }
    }
  }

  Future<void> _toggleSubtask(Task subtask, {required bool isReadOnly}) async {
    if (isReadOnly) {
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
    } on Object catch (error) {
      if (mounted) {
        setState(() => _saveError = _mapError(error));
      }
    }
  }

  Future<void> _deleteSubtask(Task subtask, {required bool isReadOnly}) async {
    if (isReadOnly) {
      return;
    }
    try {
      await ref.read(tasksControllerProvider.notifier).deleteTask(subtask.id);
    } on Object catch (error) {
      if (mounted) {
        setState(() => _saveError = _mapError(error));
      }
    }
  }

  Future<void> _reorderSubtasks(
    Task parentTask,
    List<Task> subtasks,
    int oldIndex,
    int newIndex, {
    required bool isReadOnly,
  }) async {
    if (isReadOnly) {
      return;
    }
    if (oldIndex == newIndex) {
      return;
    }
    HapticFeedback.selectionClick();
    final reordered = List<Task>.from(subtasks);
    final moved = reordered.removeAt(oldIndex);
    reordered.insert(newIndex, moved);
    try {
      await ref
          .read(tasksControllerProvider.notifier)
          .reorderTasks(
            projectId: widget.projectId,
            status: parentTask.status,
            parentId: parentTask.id,
            orderedTasks: reordered,
          );
    } on Object catch (error) {
      if (mounted) {
        setState(() => _saveError = _mapError(error));
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final scheme = context.colorScheme;
    final textTheme = context.textTheme;
    _tasksController = ref.read(tasksControllerProvider.notifier);
    final tasksAsync = ref.watch(projectTasksProvider(widget.projectId));
    final projectsAsync = ref.watch(
      projectsStreamProvider(includeArchived: true),
    );
    var effectiveReadOnly = widget.isReadOnly;
    final projects = projectsAsync.value ?? const <Project>[];
    for (final project in projects) {
      if (project.id == widget.projectId) {
        effectiveReadOnly = project.archivedAt != null;
        break;
      }
    }
    _effectiveReadOnly = effectiveReadOnly;

    if (tasksAsync.isLoading && !tasksAsync.hasValue) {
      return const Padding(
        padding: EdgeInsets.symmetric(vertical: NotSpacing.xl),
        child: Center(child: CircularProgressIndicator()),
      );
    }

    if (tasksAsync.hasError && !tasksAsync.hasValue) {
      return Padding(
        padding: const EdgeInsets.symmetric(vertical: NotSpacing.lg),
        child: Text(
          AppStrings.errorLoadProjects,
          style: textTheme.bodyMedium?.copyWith(color: scheme.error),
        ),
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
        Row(
          children: [
            Expanded(
              child: Text(
                AppStrings.taskDetailsTitle,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: textTheme.headlineSmall,
              ),
            ),
            if (_isSaving)
              Text(
                AppStrings.savingLabel,
                style: textTheme.labelSmall?.copyWith(
                  color: scheme.onSurfaceVariant,
                ),
              )
            else if (_showSaved)
              Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Icon(
                    LucideIcons.check,
                    size: NotIconSize.xs,
                    color: scheme.onSurfaceVariant,
                  ),
                  const SizedBox(width: NotSpacing.xxs),
                  Text(
                    AppStrings.savedLabel,
                    style: textTheme.labelSmall?.copyWith(
                      color: scheme.onSurfaceVariant,
                    ),
                  ),
                ],
              ),
            if (!effectiveReadOnly)
              NotButton(
                variant: NotButtonVariant.icon,
                icon: LucideIcons.ellipsisVertical,
                semanticLabel: AppStrings.taskActionsLabel,
                onPressed: () {
                  final navigator = Navigator.of(context, rootNavigator: true);
                  final hostContext = navigator.context;
                  Navigator.of(context).pop();
                  if (!hostContext.mounted) {
                    return;
                  }
                  showTaskActionsSheet(
                    hostContext,
                    task: currentTask,
                    isReadOnly: effectiveReadOnly,
                  );
                },
              ),
          ],
        ),
        const SizedBox(height: NotSpacing.sm),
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
        if (effectiveReadOnly) ...[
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
          enabled: !effectiveReadOnly,
          onChanged: (nextStatus) => _updateStatus(
            currentTask,
            nextStatus,
            isReadOnly: effectiveReadOnly,
          ),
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
          enabled: !effectiveReadOnly,
          errorText: _titleError,
          textInputAction: TextInputAction.next,
          onChanged: (_) => _scheduleAutoSave(),
        ),
        const SizedBox(height: NotSpacing.md),
        NotInput(
          label: AppStrings.descriptionLabel,
          controller: _descriptionController,
          hintText: AppStrings.descriptionHint,
          enabled: !effectiveReadOnly,
          maxLines: 3,
          onChanged: (_) => _scheduleAutoSave(),
        ),
        if (!effectiveReadOnly) ...[
          const SizedBox(height: NotSpacing.lg),
          NotColorSwatchPicker(
            selectedColor: currentTask.color,
            onSelected: (color) {
              unawaited(
                ref
                    .read(tasksControllerProvider.notifier)
                    .updateTask(
                      taskId: currentTask.id,
                      color: color,
                      clearColor: color == null && currentTask.color != null,
                    )
                    .catchError((Object error) {
                      if (mounted) {
                        setState(() => _saveError = _mapError(error));
                      }
                    }),
              );
            },
          ),
        ],
        if (_saveError != null) ...[
          const SizedBox(height: NotSpacing.xs),
          Text(
            _saveError!,
            style: textTheme.bodySmall?.copyWith(color: scheme.error),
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
            ReorderableListView.builder(
              shrinkWrap: true,
              physics: const NeverScrollableScrollPhysics(),
              buildDefaultDragHandles: false,
              itemCount: subtasks.length,
              onReorderItem: (oldIndex, newIndex) => _reorderSubtasks(
                currentTask,
                subtasks,
                oldIndex,
                newIndex,
                isReadOnly: effectiveReadOnly,
              ),
              proxyDecorator: (child, index, animation) {
                return Material(color: Colors.transparent, child: child);
              },
              itemBuilder: (context, index) {
                final subtask = subtasks[index];
                final canDrag = !effectiveReadOnly && subtasks.length > 1;
                return Row(
                  key: ValueKey('subtask_${subtask.id}'),
                  children: [
                    if (canDrag)
                      ReorderableDragStartListener(
                        index: index,
                        child: Semantics(
                          container: true,
                          label: AppStrings.reorderSubtaskLabel,
                          child: SizedBox(
                            width: 28,
                            height: NotSizes.minTouchTarget,
                            child: Center(
                              child: Icon(
                                LucideIcons.gripVertical,
                                size: NotIconSize.sm,
                                color: scheme.onSurfaceVariant,
                              ),
                            ),
                          ),
                        ),
                      ),
                    Expanded(
                      child: MergeSemantics(
                        child: Row(
                          children: [
                            SizedBox(
                              width: NotSizes.minTouchTarget,
                              height: NotSizes.minTouchTarget,
                              child: Checkbox(
                                value: subtask.status == TaskStatus.done,
                                onChanged: effectiveReadOnly
                                    ? null
                                    : (_) => _toggleSubtask(
                                        subtask,
                                        isReadOnly: effectiveReadOnly,
                                      ),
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
                          ],
                        ),
                      ),
                    ),
                    if (!effectiveReadOnly)
                      NotButton(
                        variant: NotButtonVariant.icon,
                        icon: LucideIcons.x,
                        semanticLabel:
                            '${AppStrings.removeSubtaskLabel}: ${subtask.title}',
                        onPressed: () => _deleteSubtask(
                          subtask,
                          isReadOnly: effectiveReadOnly,
                        ),
                      ),
                  ],
                );
              },
            ),
          ],
          if (!effectiveReadOnly) ...[
            const SizedBox(height: NotSpacing.sm),
            Row(
              crossAxisAlignment: CrossAxisAlignment.end,
              children: [
                Expanded(
                  child: NotInput(
                    label: AppStrings.addSubtask,
                    controller: _subtaskController,
                    focusNode: _subtaskFocusNode,
                    hintText: AppStrings.addSubtaskHint,
                    maxLines: 1,
                    enabled: !effectiveReadOnly && !_isAddingSubtask,
                    textInputAction: TextInputAction.done,
                    onChanged: (value) {
                      final parsed = parseBulletedSubtasks(value);
                      if (parsed.length != _pendingBulletSubtasks.length) {
                        setState(() => _pendingBulletSubtasks = parsed);
                      }
                    },
                    onSubmitted: (_) =>
                        _addSubtask(currentTask, isReadOnly: effectiveReadOnly),
                  ),
                ),
                const SizedBox(width: NotSpacing.sm),
                ValueListenableBuilder<TextEditingValue>(
                  valueListenable: _subtaskController,
                  builder: (context, value, _) {
                    final hasText = value.text.trim().isNotEmpty;
                    return NotButton(
                      variant: NotButtonVariant.secondary,
                      icon: LucideIcons.plus,
                      semanticLabel: AppStrings.addSubtask,
                      isLoading: _isAddingSubtask,
                      onPressed: hasText
                          ? () => _addSubtask(
                              currentTask,
                              isReadOnly: effectiveReadOnly,
                            )
                          : null,
                    );
                  },
                ),
              ],
            ),
            if (_pendingBulletSubtasks.isNotEmpty) ...[
              const SizedBox(height: NotSpacing.xs),
              Align(
                alignment: Alignment.centerLeft,
                child: NotButton(
                  size: NotButtonSize.sm,
                  variant: NotButtonVariant.secondary,
                  icon: LucideIcons.listPlus,
                  label:
                      '${AppStrings.addSubtasksAction} (${_pendingBulletSubtasks.length})',
                  onPressed: _isAddingSubtask
                      ? null
                      : () => _addPendingBulletSubtasks(
                          currentTask,
                          isReadOnly: effectiveReadOnly,
                        ),
                ),
              ),
            ],
          ],
        ],
        const SizedBox(height: NotSpacing.xl),
        _TaskLinkedNotesSection(
          task: currentTask,
          isReadOnly: effectiveReadOnly,
        ),
      ],
    );
  }
}

class _TaskLinkedNotesSection extends ConsumerWidget {
  const _TaskLinkedNotesSection({required this.task, required this.isReadOnly});

  final Task task;
  final bool isReadOnly;

  Future<void> _createLinkedNote(BuildContext context, WidgetRef ref) async {
    final router = GoRouter.maybeOf(context);
    final navigator = Navigator.of(context);
    final result = await ref
        .read(notesControllerProvider.notifier)
        .createNoteFromTask(taskId: task.id, title: task.title);
    if (!context.mounted) {
      return;
    }
    if (navigator.canPop()) {
      navigator.pop();
    }
    router?.push(AppRoutes.noteDetail(result.note.id));
  }

  Future<void> _showLinkNotePicker(
    BuildContext context,
    WidgetRef ref,
    List<NoteSummary> unlinkedNotes,
  ) async {
    final selectedNoteId = await showNotBottomSheet<String>(
      context: context,
      builder: (sheetContext) {
        return Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Text(
              AppStrings.selectNoteToLink,
              style: sheetContext.textTheme.headlineSmall,
            ),
            const SizedBox(height: NotSpacing.sm),
            if (unlinkedNotes.isEmpty)
              Padding(
                padding: const EdgeInsets.symmetric(vertical: NotSpacing.md),
                child: Text(
                  AppStrings.emptyNotesTitle,
                  style: sheetContext.textTheme.bodyMedium?.copyWith(
                    color: sheetContext.colorScheme.onSurfaceVariant,
                  ),
                ),
              )
            else
              for (final note in unlinkedNotes)
                ListTile(
                  minTileHeight: NotSizes.minTouchTarget,
                  leading: const Icon(
                    LucideIcons.notebookText,
                    size: NotIconSize.md,
                  ),
                  title: Text(
                    note.title.isEmpty ? AppStrings.untitledNote : note.title,
                  ),
                  onTap: () => Navigator.of(sheetContext).pop(note.id),
                ),
          ],
        );
      },
    );
    if (selectedNoteId == null) {
      return;
    }
    await ref
        .read(notesControllerProvider.notifier)
        .linkTaskAndNote(taskId: task.id, noteId: selectedNoteId);
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final scheme = context.colorScheme;
    final textTheme = context.textTheme;
    final links =
        ref.watch(taskLinksProvider(task.id)).value ?? const <TaskNoteLink>[];
    final projectNotes =
        ref.watch(projectNotesProvider(task.projectId)).value ??
        const <NoteSummary>[];
    final notesById = <String, NoteSummary>{
      for (final note in projectNotes) note.id: note,
    };
    final linkedPairs = <({TaskNoteLink link, NoteSummary note})>[];
    for (final link in links) {
      final note = notesById[link.noteId];
      if (note != null) {
        linkedPairs.add((link: link, note: note));
      }
    }
    final linkedIds = links.map((link) => link.noteId).toSet();
    final unlinkedNotes = projectNotes
        .where((note) => !linkedIds.contains(note.id))
        .toList();

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Wrap(
          alignment: WrapAlignment.spaceBetween,
          crossAxisAlignment: WrapCrossAlignment.center,
          spacing: NotSpacing.xs,
          runSpacing: NotSpacing.xs,
          children: [
            Row(
              mainAxisSize: MainAxisSize.min,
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
            if (!isReadOnly)
              Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  NotButton(
                    label: AppStrings.linkNote,
                    size: NotButtonSize.sm,
                    variant: NotButtonVariant.outline,
                    onPressed: () =>
                        _showLinkNotePicker(context, ref, unlinkedNotes),
                  ),
                  const SizedBox(width: NotSpacing.xs),
                  NotButton(
                    label: AppStrings.createLinkedNote,
                    icon: LucideIcons.plus,
                    size: NotButtonSize.sm,
                    variant: NotButtonVariant.secondary,
                    onPressed: () => _createLinkedNote(context, ref),
                  ),
                ],
              ),
          ],
        ),
        const SizedBox(height: NotSpacing.xs),
        if (linkedPairs.isEmpty)
          Text(AppStrings.noLinkedNotes, style: textTheme.bodySmall)
        else
          for (final pair in linkedPairs) ...[
            NotCard(
              size: NotCardSize.sm,
              onTap: () {
                final router = GoRouter.maybeOf(context);
                Navigator.of(context).pop();
                router?.push(AppRoutes.noteDetail(pair.note.id));
              },
              child: Row(
                children: [
                  Icon(
                    LucideIcons.notebookText,
                    size: NotIconSize.sm,
                    color: scheme.onSurfaceVariant,
                  ),
                  const SizedBox(width: NotSpacing.sm),
                  Expanded(
                    child: Text(
                      pair.note.title.isEmpty
                          ? AppStrings.untitledNote
                          : pair.note.title,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: textTheme.bodyMedium,
                    ),
                  ),
                  if (!isReadOnly)
                    NotButton(
                      variant: NotButtonVariant.icon,
                      icon: LucideIcons.unlink,
                      semanticLabel: AppStrings.unlink,
                      onPressed: () => ref
                          .read(notesControllerProvider.notifier)
                          .unlinkTaskAndNote(pair.link.id),
                    ),
                ],
              ),
            ),
            const SizedBox(height: NotSpacing.xs),
          ],
      ],
    );
  }
}
