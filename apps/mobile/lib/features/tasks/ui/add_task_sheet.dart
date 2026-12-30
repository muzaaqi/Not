import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:material_ui/material_ui.dart';

import '../../../core/strings/app_strings.dart';
import '../../../core/theme/theme.dart';
import '../../../core/widgets/widgets.dart';
import '../../projects/data/project_model.dart';
import '../../projects/providers/projects_providers.dart';
import '../data/bullet_list_parser.dart';
import '../data/project_shortcut_parser.dart';
import '../data/task_model.dart';
import '../providers/board_ui_providers.dart';
import '../providers/tasks_providers.dart';

Future<Task?> showAddTaskSheet(
  BuildContext context, {
  required String projectId,
  TaskStatus initialStatus = TaskStatus.todo,
}) {
  final hostMessenger = ScaffoldMessenger.maybeOf(context);
  return showNotBottomSheet<Task>(
    context: context,
    title: AppStrings.addTask,
    builder: (sheetContext) {
      return _AddTaskSheetBody(
        projectId: projectId,
        initialStatus: initialStatus,
        hostMessenger: hostMessenger,
      );
    },
  );
}

class _AddTaskSheetBody extends ConsumerStatefulWidget {
  const _AddTaskSheetBody({
    required this.projectId,
    required this.initialStatus,
    this.hostMessenger,
  });

  final String projectId;
  final TaskStatus initialStatus;
  final ScaffoldMessengerState? hostMessenger;

  @override
  ConsumerState<_AddTaskSheetBody> createState() => _AddTaskSheetBodyState();
}

class _AddTaskSheetBodyState extends ConsumerState<_AddTaskSheetBody> {
  final TextEditingController _titleController = TextEditingController();
  final TextEditingController _descriptionController = TextEditingController();
  final TextEditingController _subtaskController = TextEditingController();
  final FocusNode _titleFocusNode = FocusNode();

  late TaskStatus _status;
  late String _targetProjectId;
  NotCardColor? _selectedColor;
  List<String> _subtasks = <String>[];
  List<String> _pendingBulletSubtasks = const <String>[];
  String? _matchedShortcutToken;
  bool _restoredDraft = false;
  bool _isSubmitting = false;
  String? _titleError;
  String? _submitError;

  @override
  void initState() {
    super.initState();
    _targetProjectId = widget.projectId;
    final existingDraft = ref.read(addTaskDraftsProvider)[widget.projectId];
    if (existingDraft != null && existingDraft.hasContent) {
      _titleController.text = existingDraft.title;
      _descriptionController.text = existingDraft.description;
      _status = existingDraft.status;
      _subtasks = List<String>.from(existingDraft.subtasks);
      _restoredDraft = true;
    } else {
      _status = widget.initialStatus;
    }
  }

  @override
  void dispose() {
    _titleFocusNode.dispose();
    _titleController.dispose();
    _descriptionController.dispose();
    _subtaskController.dispose();
    super.dispose();
  }

  void _syncDraft() {
    ref
        .read(addTaskDraftsProvider.notifier)
        .saveDraft(
          widget.projectId,
          AddTaskDraft(
            title: _titleController.text,
            description: _descriptionController.text,
            status: _status,
            subtasks: _subtasks,
          ),
        );
  }

  void _addDraftSubtask() {
    final trimmed = _subtaskController.text.trim();
    if (trimmed.isEmpty) {
      return;
    }
    HapticFeedback.selectionClick();
    setState(() {
      _subtasks = [..._subtasks, trimmed];
      _pendingBulletSubtasks = const <String>[];
      _subtaskController.clear();
    });
    _syncDraft();
  }

  void _addPendingBulletSubtasks() {
    if (_pendingBulletSubtasks.isEmpty) {
      return;
    }
    HapticFeedback.selectionClick();
    setState(() {
      _subtasks = [..._subtasks, ..._pendingBulletSubtasks];
      _pendingBulletSubtasks = const <String>[];
      _subtaskController.clear();
    });
    _syncDraft();
  }

  void _removeDraftSubtask(int index) {
    setState(() {
      _subtasks = List<String>.from(_subtasks)..removeAt(index);
    });
    _syncDraft();
  }

  void _cancel() {
    ref.read(addTaskDraftsProvider.notifier).clearDraft(widget.projectId);
    Navigator.of(context).pop();
  }

  Future<void> _submit({bool addAnother = false}) async {
    if (_isSubmitting) {
      return;
    }
    final activeProjects =
        ref.read(projectsStreamProvider(includeArchived: false)).value ??
        const <Project>[];
    final rawTitle = _titleController.text.trim();
    final shortcut = parseProjectShortcut(rawTitle, activeProjects);
    final trimmedTitle = shortcut?.cleanedTitle ?? rawTitle;
    final targetProjectId = shortcut?.project.id ?? _targetProjectId;
    if (trimmedTitle.isEmpty) {
      setState(() => _titleError = AppStrings.taskTitleRequired);
      return;
    }

    setState(() {
      _titleError = null;
      _submitError = null;
      _isSubmitting = true;
    });

    try {
      final controller = ref.read(tasksControllerProvider.notifier);
      final created = await controller.createTask(
        projectId: targetProjectId,
        title: trimmedTitle,
        description: _descriptionController.text.trim(),
        status: _status,
        color: _selectedColor,
      );
      for (final subtaskTitle in _subtasks) {
        await controller.createTask(
          projectId: targetProjectId,
          parentId: created.id,
          title: subtaskTitle,
        );
      }
      ref.read(addTaskDraftsProvider.notifier).clearDraft(widget.projectId);
      if (!mounted) {
        return;
      }
      if (addAnother) {
        setState(() {
          _titleController.clear();
          _descriptionController.clear();
          _subtaskController.clear();
          _selectedColor = null;
          _subtasks = <String>[];
          _pendingBulletSubtasks = const <String>[];
          _matchedShortcutToken = null;
          _restoredDraft = false;
          _isSubmitting = false;
        });
        _titleFocusNode.requestFocus();
        if (widget.hostMessenger != null && widget.hostMessenger!.mounted) {
          widget.hostMessenger!
            ..hideCurrentSnackBar()
            ..showSnackBar(
              const SnackBar(content: Text(AppStrings.taskCreated)),
            );
        }
        return;
      }
      Navigator.of(context).pop(created);
      if (widget.hostMessenger != null && widget.hostMessenger!.mounted) {
        widget.hostMessenger!
          ..hideCurrentSnackBar()
          ..showSnackBar(const SnackBar(content: Text(AppStrings.taskCreated)));
      }
    } on Object catch (error) {
      if (!mounted) {
        return;
      }
      final message =
          error is StateError &&
              error.message == AppStrings.projectArchivedReadOnlyError
          ? AppStrings.projectArchivedReadOnlyError
          : AppStrings.errorUnknown;
      setState(() {
        _submitError = message;
        _isSubmitting = false;
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    final scheme = context.colorScheme;
    final textTheme = context.textTheme;

    final activeProjects =
        ref.watch(projectsStreamProvider(includeArchived: false)).value ??
        const <Project>[];
    String? matchedProjectName;
    if (_matchedShortcutToken != null) {
      for (final project in activeProjects) {
        if (project.id == _targetProjectId) {
          matchedProjectName = project.name;
          break;
        }
      }
    }

    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        if (_restoredDraft) ...[
          Align(
            alignment: Alignment.centerLeft,
            child: NotBadge(
              label: AppStrings.draftRestoredLabel,
              icon: LucideIcons.history,
              variant: NotBadgeVariant.neutral,
            ),
          ),
          const SizedBox(height: NotSpacing.md),
        ],
        NotSegmentedControl<TaskStatus>(
          selected: _status,
          onChanged: (nextStatus) {
            setState(() => _status = nextStatus);
            _syncDraft();
          },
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
          focusNode: _titleFocusNode,
          hintText: AppStrings.taskTitleHint,
          errorText: _titleError,
          autofocus: true,
          textInputAction: TextInputAction.next,
          onChanged: (value) {
            final shortcut = parseProjectShortcut(value, activeProjects);
            setState(() {
              if (_titleError != null) {
                _titleError = null;
              }
              if (shortcut != null) {
                _matchedShortcutToken = shortcut.matchedToken;
                _targetProjectId = shortcut.project.id;
              } else {
                _matchedShortcutToken = null;
                _targetProjectId = widget.projectId;
              }
            });
            _syncDraft();
          },
        ),
        if (matchedProjectName != null) ...[
          const SizedBox(height: NotSpacing.xs),
          Align(
            alignment: Alignment.centerLeft,
            child: NotBadge(
              label: '${AppStrings.shortcutMatchedPrefix} $matchedProjectName',
              icon: LucideIcons.hash,
              variant: NotBadgeVariant.primarySoft,
            ),
          ),
        ],
        const SizedBox(height: NotSpacing.md),
        NotInput(
          label: AppStrings.descriptionLabel,
          controller: _descriptionController,
          hintText: AppStrings.descriptionHint,
          maxLines: 3,
          onChanged: (_) => _syncDraft(),
        ),
        const SizedBox(height: NotSpacing.lg),
        NotColorSwatchPicker(
          selectedColor: _selectedColor,
          enabled: !_isSubmitting,
          onSelected: (color) => setState(() => _selectedColor = color),
        ),
        const SizedBox(height: NotSpacing.xl),
        Row(
          children: [
            Expanded(
              child: Text(
                AppStrings.subtasksLabel,
                style: textTheme.labelLarge,
              ),
            ),
            if (_subtasks.isNotEmpty)
              Text(
                '${_subtasks.length}',
                style: textTheme.bodySmall?.copyWith(
                  color: scheme.onSurfaceVariant,
                  fontFeatures: const [FontFeature.tabularFigures()],
                ),
              ),
          ],
        ),
        if (_subtasks.isNotEmpty) ...[
          const SizedBox(height: NotSpacing.sm),
          for (var index = 0; index < _subtasks.length; index++)
            Row(
              children: [
                Icon(
                  LucideIcons.circle,
                  size: NotIconSize.sm,
                  color: scheme.onSurfaceVariant,
                ),
                const SizedBox(width: NotSpacing.sm),
                Expanded(
                  child: Text(_subtasks[index], style: textTheme.bodyMedium),
                ),
                NotButton(
                  variant: NotButtonVariant.icon,
                  icon: LucideIcons.x,
                  semanticLabel:
                      '${AppStrings.removeSubtaskLabel}: ${_subtasks[index]}',
                  onPressed: () => _removeDraftSubtask(index),
                ),
              ],
            ),
        ],
        const SizedBox(height: NotSpacing.sm),
        Row(
          crossAxisAlignment: CrossAxisAlignment.end,
          children: [
            Expanded(
              child: NotInput(
                label: AppStrings.addSubtask,
                controller: _subtaskController,
                hintText: AppStrings.addSubtaskHint,
                maxLines: 1,
                textInputAction: TextInputAction.done,
                onChanged: (value) {
                  final parsed = parseBulletedSubtasks(value);
                  if (parsed.length != _pendingBulletSubtasks.length) {
                    setState(() => _pendingBulletSubtasks = parsed);
                  }
                },
                onSubmitted: (_) => _addDraftSubtask(),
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
                  onPressed: hasText ? _addDraftSubtask : null,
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
              onPressed: _addPendingBulletSubtasks,
            ),
          ),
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
            Flexible(
              child: Text(
                AppStrings.linkedNotesLabel,
                style: textTheme.labelLarge,
              ),
            ),
          ],
        ),
        const SizedBox(height: NotSpacing.xs),
        Text(AppStrings.linkedNotesPlaceholder, style: textTheme.bodySmall),
        if (_submitError != null) ...[
          const SizedBox(height: NotSpacing.md),
          Text(
            _submitError!,
            style: textTheme.bodySmall?.copyWith(color: scheme.error),
          ),
        ],
        const SizedBox(height: NotSpacing.xl),
        Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Row(
              children: [
                NotButton(
                  label: AppStrings.cancel,
                  variant: NotButtonVariant.outline,
                  onPressed: _isSubmitting ? null : _cancel,
                ),
                const SizedBox(width: NotSpacing.sm),
                Expanded(
                  child: NotButton(
                    label: AppStrings.addTask,
                    icon: LucideIcons.plus,
                    expand: true,
                    isLoading: _isSubmitting,
                    onPressed: _submit,
                  ),
                ),
              ],
            ),
            const SizedBox(height: NotSpacing.xs),
            NotButton(
              label: AppStrings.saveAndAddAnother,
              variant: NotButtonVariant.ghost,
              expand: true,
              onPressed: _isSubmitting ? null : () => _submit(addAnother: true),
            ),
          ],
        ),
      ],
    );
  }
}
