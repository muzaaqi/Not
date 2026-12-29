import 'dart:async';

import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:material_ui/material_ui.dart';

import '../../../core/router/app_routes.dart';
import '../../../core/router/app_shell.dart';
import '../../../core/settings/swipe_actions_provider.dart';
import '../../../core/strings/app_strings.dart';
import '../../../core/sync/sync_providers.dart';
import '../../../core/theme/theme.dart';
import '../../../core/widgets/widgets.dart';
import '../../home/data/recent_items_store.dart';
import '../../notes/providers/notes_providers.dart';
import '../../notes/ui/create_note_sheet.dart';
import '../../notes/ui/note_actions_sheet.dart';
import '../../notes/ui/note_card.dart';
import '../../projects/data/project_model.dart';
import '../../projects/providers/projects_providers.dart';
import '../../projects/ui/project_actions_sheet.dart';
import '../data/task_model.dart';
import '../providers/board_ui_providers.dart';
import '../providers/tasks_providers.dart';
import 'add_task_sheet.dart';
import 'task_actions_sheet.dart';
import 'task_card.dart';
import 'task_detail_sheet.dart';

class ProjectBoardScreen extends ConsumerStatefulWidget {
  const ProjectBoardScreen({super.key, required this.projectId});

  final String projectId;

  @override
  ConsumerState<ProjectBoardScreen> createState() => _ProjectBoardScreenState();
}

class _ProjectBoardScreenState extends ConsumerState<ProjectBoardScreen> {
  final TextEditingController _notesSearchController = TextEditingController();
  ProjectSection _section = ProjectSection.board;
  TaskStatus _selectedStatus = TaskStatus.todo;
  String _notesQuery = '';
  final Set<String> _advancingTaskIds = <String>{};
  final Set<String> _selectedTaskIds = <String>{};
  bool _isSelectionMode = false;
  bool _doneCollapsed = false;
  bool _recordedRecentOpen = false;

  void _toggleSelection(String taskId) {
    setState(() {
      if (_selectedTaskIds.contains(taskId)) {
        _selectedTaskIds.remove(taskId);
      } else {
        _selectedTaskIds.add(taskId);
      }
      if (_selectedTaskIds.isEmpty) {
        _isSelectionMode = false;
      }
    });
  }

  void _enterSelection(String taskId) {
    HapticFeedback.selectionClick();
    setState(() {
      _isSelectionMode = true;
      _selectedTaskIds.add(taskId);
    });
  }

  void _clearSelection() {
    setState(() {
      _isSelectionMode = false;
      _selectedTaskIds.clear();
    });
  }

  Future<void> _bulkChangeStatus(TaskStatus targetStatus) async {
    final ids = List<String>.from(_selectedTaskIds);
    final controller = ref.read(tasksControllerProvider.notifier);
    _clearSelection();
    for (final id in ids) {
      await controller.updateTask(taskId: id, status: targetStatus);
    }
  }

  Future<void> _bulkMoveToProject(List<Project> targetProjects) async {
    if (targetProjects.isEmpty) {
      return;
    }
    final chosenProjectId = await showNotBottomSheet<String>(
      context: context,
      title: AppStrings.moveToProject,
      builder: (pickerContext) {
        return Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            for (final project in targetProjects)
              ListTile(
                minTileHeight: NotSizes.minTouchTarget,
                leading: const Icon(LucideIcons.folder, size: NotIconSize.md),
                title: Text(project.name),
                onTap: () => Navigator.of(pickerContext).pop(project.id),
              ),
          ],
        );
      },
    );
    if (chosenProjectId == null || !mounted) {
      return;
    }
    final ids = List<String>.from(_selectedTaskIds);
    final controller = ref.read(tasksControllerProvider.notifier);
    _clearSelection();
    for (final id in ids) {
      await controller.moveTask(taskId: id, targetProjectId: chosenProjectId);
    }
  }

  Future<void> _bulkDeleteSelected() async {
    final confirmed = await showDialog<bool>(
      context: context,
      useRootNavigator: true,
      builder: (dialogContext) => AlertDialog(
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(NotRadius.xl4),
        ),
        title: const Text(AppStrings.bulkDeleteConfirmTitle),
        content: const Text(AppStrings.bulkDeleteConfirmBody),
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
      ),
    );
    if (confirmed != true || !mounted) {
      return;
    }
    final messenger = ScaffoldMessenger.maybeOf(context);
    final ids = List<String>.from(_selectedTaskIds);
    final controller = ref.read(tasksControllerProvider.notifier);
    _clearSelection();
    for (final id in ids) {
      await controller.deleteTask(id);
    }
    if (messenger != null && messenger.mounted) {
      messenger
        ..hideCurrentSnackBar()
        ..showSnackBar(
          const SnackBar(
            behavior: SnackBarBehavior.floating,
            duration: NotDuration.toast,
            content: Text(AppStrings.bulkDeletedToast),
          ),
        );
    }
  }

  Future<void> _archiveAllDone(List<Task> doneTasks) async {
    if (doneTasks.isEmpty) {
      return;
    }
    final confirmed = await showDialog<bool>(
      context: context,
      useRootNavigator: true,
      builder: (dialogContext) => AlertDialog(
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(NotRadius.xl4),
        ),
        title: const Text(AppStrings.archiveAllDoneConfirmTitle),
        content: const Text(AppStrings.archiveAllDoneConfirmBody),
        actions: [
          NotButton(
            label: AppStrings.cancel,
            variant: NotButtonVariant.outline,
            onPressed: () => Navigator.of(dialogContext).pop(false),
          ),
          NotButton(
            label: AppStrings.archiveAllDone,
            variant: NotButtonVariant.destructive,
            onPressed: () => Navigator.of(dialogContext).pop(true),
          ),
        ],
      ),
    );
    if (confirmed != true || !mounted) {
      return;
    }
    final messenger = ScaffoldMessenger.maybeOf(context);
    final controller = ref.read(tasksControllerProvider.notifier);
    for (final task in doneTasks) {
      await controller.deleteTask(task.id);
    }
    if (messenger != null && messenger.mounted) {
      messenger
        ..hideCurrentSnackBar()
        ..showSnackBar(
          const SnackBar(
            behavior: SnackBarBehavior.floating,
            duration: NotDuration.toast,
            content: Text(AppStrings.archivedDoneToast),
          ),
        );
    }
  }

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) {
        return;
      }
      ref.read(activeBoardStatusProvider.notifier).setStatus(_selectedStatus);
      ref
          .read(activeProjectSectionProvider.notifier)
          .setSection(ProjectSection.board);
    });
  }

  @override
  void dispose() {
    _notesSearchController.dispose();
    super.dispose();
  }

  String _statusLabel(TaskStatus status) {
    return switch (status) {
      TaskStatus.todo => AppStrings.statusTodo,
      TaskStatus.doing => AppStrings.statusDoing,
      TaskStatus.done => AppStrings.statusDone,
    };
  }

  Future<void> _moveTaskStatus(Task task, TaskStatus targetStatus) async {
    if (_advancingTaskIds.contains(task.id)) {
      return;
    }
    final messenger = ScaffoldMessenger.maybeOf(context);
    final controller = ref.read(tasksControllerProvider.notifier);
    final previousStatus = task.status;
    if (targetStatus == previousStatus) {
      return;
    }
    _advancingTaskIds.add(task.id);

    try {
      await controller.updateTask(taskId: task.id, status: targetStatus);
    } on Object {
      _advancingTaskIds.remove(task.id);
      if (messenger != null && messenger.mounted) {
        messenger
          ..hideCurrentSnackBar()
          ..showSnackBar(
            const SnackBar(content: Text(AppStrings.errorUnknown)),
          );
      }
      return;
    }
    _advancingTaskIds.remove(task.id);

    if (messenger == null || !messenger.mounted) {
      return;
    }
    messenger
      ..hideCurrentSnackBar()
      ..showSnackBar(
        SnackBar(
          behavior: SnackBarBehavior.floating,
          duration: NotDuration.toast,
          content: Text(
            '${AppStrings.movedToStatus} ${_statusLabel(targetStatus)}',
          ),
          action: SnackBarAction(
            label: AppStrings.undo,
            onPressed: () {
              unawaited(
                controller
                    .updateTask(taskId: task.id, status: previousStatus)
                    .catchError((Object _) {
                      if (messenger.mounted) {
                        messenger
                          ..hideCurrentSnackBar()
                          ..showSnackBar(
                            const SnackBar(
                              content: Text(AppStrings.errorUnknown),
                            ),
                          );
                      }
                    }),
              );
            },
          ),
        ),
      );
  }

  Future<void> _reorderColumn(
    List<Task> currentColumn,
    int oldIndex,
    int newIndex,
  ) async {
    if (oldIndex == newIndex) {
      return;
    }
    HapticFeedback.selectionClick();
    final reordered = List<Task>.from(currentColumn);
    final moved = reordered.removeAt(oldIndex);
    reordered.insert(newIndex, moved);
    final messenger = ScaffoldMessenger.maybeOf(context);
    try {
      await ref
          .read(tasksControllerProvider.notifier)
          .reorderTasks(
            projectId: widget.projectId,
            status: _selectedStatus,
            orderedTasks: reordered,
          );
    } on Object {
      if (messenger != null && messenger.mounted) {
        messenger
          ..hideCurrentSnackBar()
          ..showSnackBar(
            const SnackBar(content: Text(AppStrings.errorUnknown)),
          );
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final scheme = context.colorScheme;
    final notColors = context.notColors;
    final textTheme = context.textTheme;
    final projectsAsync = ref.watch(
      projectsStreamProvider(includeArchived: true),
    );
    final tasksAsync = ref.watch(projectTasksProvider(widget.projectId));
    final linkCounts =
        ref.watch(projectTaskLinkCountsProvider(widget.projectId)).value ??
        const <String, int>{};

    final projects = projectsAsync.value ?? const <Project>[];
    Project? project;
    for (final candidate in projects) {
      if (candidate.id == widget.projectId) {
        project = candidate;
        break;
      }
    }

    if (projectsAsync.isLoading && !projectsAsync.hasValue) {
      return const Scaffold(body: Center(child: CircularProgressIndicator()));
    }

    if (projectsAsync.hasError && !projectsAsync.hasValue) {
      return Scaffold(
        appBar: AppBar(title: const Text(AppStrings.navProjects)),
        body: NotEmptyState(
          icon: LucideIcons.circleAlert,
          mediaVariant: NotEmptyMediaVariant.icon,
          title: AppStrings.errorUnknown,
          description: AppStrings.errorLoadProjects,
          actionLabel: AppStrings.retry,
          onAction: () =>
              ref.invalidate(projectsStreamProvider(includeArchived: true)),
        ),
      );
    }

    if (project == null) {
      return Scaffold(
        appBar: AppBar(title: const Text(AppStrings.navProjects)),
        body: const NotEmptyState(
          icon: LucideIcons.folderX,
          mediaVariant: NotEmptyMediaVariant.icon,
          title: AppStrings.projectNotFound,
          description: AppStrings.errorNotFound,
        ),
      );
    }

    final currentProject = project;
    final isReadOnly = currentProject.archivedAt != null;
    if (!_recordedRecentOpen) {
      _recordedRecentOpen = true;
      unawaited(
        RecentItemsStore().record(
          RecentItem(
            type: RecentEntityType.project,
            id: currentProject.id,
            title: currentProject.name,
            openedAt: DateTime.now().toUtc(),
          ),
        ),
      );
    }

    Widget buildNotesSection() {
      final notesAsync = ref.watch(projectNotesProvider(widget.projectId));
      final noteLinkCounts =
          ref.watch(allNoteLinkCountsProvider).value ?? const <String, int>{};
      final noteSwipeConfig = ref.watch(noteSwipeActionsProvider);

      return notesAsync.when(
        loading: () => const Center(child: CircularProgressIndicator()),
        error: (_, _) => NotEmptyState(
          icon: LucideIcons.circleAlert,
          mediaVariant: NotEmptyMediaVariant.icon,
          title: AppStrings.errorUnknown,
          description: AppStrings.errorLoadNotes,
          actionLabel: AppStrings.retry,
          onAction: () =>
              ref.invalidate(projectNotesProvider(widget.projectId)),
        ),
        data: (notes) {
          if (notes.isEmpty) {
            return NotEmptyState(
              icon: LucideIcons.notebookPen,
              mediaVariant: NotEmptyMediaVariant.icon,
              title: AppStrings.emptyNotesTitle,
              description: AppStrings.emptyNotesBody,
              actionLabel: isReadOnly ? null : AppStrings.createNote,
              onAction: isReadOnly
                  ? null
                  : () => showCreateNoteSheet(
                      context,
                      initialProjectId: widget.projectId,
                    ),
            );
          }

          final normalizedQuery = _notesQuery.trim().toLowerCase();
          final filtered = normalizedQuery.isEmpty
              ? notes
              : notes
                    .where(
                      (note) =>
                          note.title.toLowerCase().contains(normalizedQuery) ||
                          note.bodyPreview.toLowerCase().contains(
                            normalizedQuery,
                          ),
                    )
                    .toList();

          return Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Padding(
                padding: const EdgeInsets.fromLTRB(
                  NotSpacing.lg,
                  0,
                  NotSpacing.lg,
                  NotSpacing.md,
                ),
                child: NotSearchBar(
                  controller: _notesSearchController,
                  onChanged: (value) {
                    setState(() => _notesQuery = value);
                  },
                  onClear: () {
                    setState(() => _notesQuery = '');
                  },
                ),
              ),
              Expanded(
                child: RefreshIndicator(
                  onRefresh: () => ref.read(syncEngineProvider).syncNow(),
                  child: CustomScrollView(
                    physics: const AlwaysScrollableScrollPhysics(),
                    slivers: [
                      if (filtered.isEmpty)
                        SliverFillRemaining(
                          hasScrollBody: false,
                          child: NotEmptyState(
                            icon: LucideIcons.searchX,
                            mediaVariant: NotEmptyMediaVariant.icon,
                            title: AppStrings.noMatchingNotesTitle,
                            description: AppStrings.noMatchingNotesBody,
                            actionLabel: AppStrings.clearFilters,
                            onAction: () {
                              _notesSearchController.clear();
                              setState(() => _notesQuery = '');
                            },
                          ),
                        )
                      else
                        SliverPadding(
                          padding: EdgeInsets.fromLTRB(
                            NotSpacing.lg,
                            0,
                            NotSpacing.lg,
                            AppShell.bottomClearance +
                                MediaQuery.paddingOf(context).bottom,
                          ),
                          sliver: SliverList.separated(
                            itemCount: filtered.length,
                            separatorBuilder: (_, _) =>
                                const SizedBox(height: NotSpacing.md),
                            itemBuilder: (context, index) {
                              final note = filtered[index];
                              void runNoteSwipe(NoteSwipeAction action) {
                                if (isReadOnly) {
                                  return;
                                }
                                switch (action) {
                                  case NoteSwipeAction.pin:
                                    ref
                                        .read(notesControllerProvider.notifier)
                                        .updateNote(
                                          noteId: note.id,
                                          pinned: note.pinnedAt == null,
                                        );
                                  case NoteSwipeAction.move:
                                    showNoteActionsSheet(
                                      context,
                                      note: note,
                                      isReadOnly: isReadOnly,
                                    );
                                  case NoteSwipeAction.delete:
                                    confirmAndDeleteNote(context, note: note);
                                  case NoteSwipeAction.none:
                                    return;
                                }
                              }

                              return NoteCard(
                                note: note,
                                linkedTasksCount: noteLinkCounts[note.id] ?? 0,
                                swipeRightAction: isReadOnly
                                    ? NoteSwipeAction.none
                                    : noteSwipeConfig.swipeRight,
                                swipeLeftAction: isReadOnly
                                    ? NoteSwipeAction.none
                                    : noteSwipeConfig.swipeLeft,
                                onSwipeRight: isReadOnly
                                    ? null
                                    : () => runNoteSwipe(
                                        noteSwipeConfig.swipeRight,
                                      ),
                                onSwipeLeft: isReadOnly
                                    ? null
                                    : () => runNoteSwipe(
                                        noteSwipeConfig.swipeLeft,
                                      ),
                                onTap: () =>
                                    GoRouter.maybeOf(context)
                                        ?.push(AppRoutes.noteDetail(note.id)),
                                onLongPress: () => showNoteActionsSheet(
                                  context,
                                  note: note,
                                  isReadOnly: isReadOnly,
                                ),
                              );
                            },
                          ),
                        ),
                    ],
                  ),
                ),
              ),
            ],
          );
        },
      );
    }

    return Scaffold(
      appBar: AppBar(
        title: Text(
          currentProject.name,
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
        ),
        actions: [
          NotButton(
            variant: NotButtonVariant.icon,
            icon: LucideIcons.ellipsisVertical,
            semanticLabel: AppStrings.projectActionsLabel,
            onPressed: () =>
                showProjectActionsSheet(context, project: currentProject),
          ),
        ],
      ),
      body: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          if (isReadOnly)
            Padding(
              padding: const EdgeInsets.fromLTRB(
                NotSpacing.lg,
                0,
                NotSpacing.lg,
                NotSpacing.sm,
              ),
              child: Container(
                padding: const EdgeInsets.symmetric(
                  horizontal: NotSpacing.lg,
                  vertical: NotSpacing.md,
                ),
                decoration: BoxDecoration(
                  color: notColors.warningSoft,
                  borderRadius: BorderRadius.circular(NotRadius.xl2),
                ),
                child: Row(
                  children: [
                    Icon(
                      LucideIcons.archive,
                      size: NotIconSize.md,
                      color: notColors.warningSoftForeground,
                    ),
                    const SizedBox(width: NotSpacing.sm),
                    Expanded(
                      child: Text(
                        AppStrings.projectArchivedReadOnlyError,
                        style: textTheme.labelMedium?.copyWith(
                          color: notColors.warningSoftForeground,
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            ),
          Padding(
            padding: const EdgeInsets.fromLTRB(
              NotSpacing.lg,
              NotSpacing.xs,
              NotSpacing.lg,
              NotSpacing.sm,
            ),
            child: NotSegmentedControl<ProjectSection>(
              selected: _section,
              onChanged: (section) {
                setState(() => _section = section);
                ref
                    .read(activeProjectSectionProvider.notifier)
                    .setSection(section);
              },
              segments: const [
                NotSegment<ProjectSection>(
                  value: ProjectSection.board,
                  label: AppStrings.tabBoard,
                  icon: LucideIcons.kanban,
                ),
                NotSegment<ProjectSection>(
                  value: ProjectSection.notes,
                  label: AppStrings.tabNotes,
                  icon: LucideIcons.notebookPen,
                ),
              ],
            ),
          ),
          Expanded(
            child: _section == ProjectSection.notes
                ? buildNotesSection()
                : tasksAsync.when(
                    loading: () =>
                        const Center(child: CircularProgressIndicator()),
                    error: (_, _) => NotEmptyState(
                      icon: LucideIcons.circleAlert,
                      mediaVariant: NotEmptyMediaVariant.icon,
                      title: AppStrings.errorUnknown,
                      description: AppStrings.errorLoadProjects,
                      actionLabel: AppStrings.retry,
                      onAction: () => ref.invalidate(
                        projectTasksProvider(widget.projectId),
                      ),
                    ),
                    data: (allTasks) {
                      final subtasksByParent = <String, List<Task>>{};
                      final todoTasks = <Task>[];
                      final doingTasks = <Task>[];
                      final doneTasks = <Task>[];

                      for (final task in allTasks) {
                        if (task.parentId != null) {
                          subtasksByParent
                              .putIfAbsent(task.parentId!, () => <Task>[])
                              .add(task);
                          continue;
                        }
                        switch (task.status) {
                          case TaskStatus.todo:
                            todoTasks.add(task);
                          case TaskStatus.doing:
                            doingTasks.add(task);
                          case TaskStatus.done:
                            doneTasks.add(task);
                        }
                      }

                      final activeColumn = switch (_selectedStatus) {
                        TaskStatus.todo => todoTasks,
                        TaskStatus.doing => doingTasks,
                        TaskStatus.done => doneTasks,
                      };
                      final targetMoveProjects = projects
                          .where(
                            (candidate) =>
                                candidate.archivedAt == null &&
                                candidate.id != widget.projectId,
                          )
                          .toList();

                      return Column(
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: [
                          if (_isSelectionMode && !isReadOnly)
                            Padding(
                              padding: const EdgeInsets.fromLTRB(
                                NotSpacing.lg,
                                NotSpacing.xs,
                                NotSpacing.lg,
                                NotSpacing.sm,
                              ),
                              child: NotCard(
                                size: NotCardSize.sm,
                                color: scheme.surfaceContainerLow,
                                borderColor: scheme.primary.withValues(
                                  alpha: 0.28,
                                ),
                                showShadow: false,
                                padding: const EdgeInsets.fromLTRB(
                                  NotSpacing.sm,
                                  NotSpacing.xs,
                                  NotSpacing.sm,
                                  NotSpacing.sm,
                                ),
                                child: Column(
                                  crossAxisAlignment:
                                      CrossAxisAlignment.stretch,
                                  children: [
                                    Row(
                                      children: [
                                        NotButton(
                                          size: NotButtonSize.sm,
                                          variant: NotButtonVariant.icon,
                                          icon: LucideIcons.x,
                                          semanticLabel: AppStrings.cancel,
                                          onPressed: _clearSelection,
                                        ),
                                        Expanded(
                                          child: Text(
                                            '${_selectedTaskIds.length} ${AppStrings.selectedSuffix}',
                                            maxLines: 1,
                                            overflow: TextOverflow.ellipsis,
                                            style: textTheme.titleSmall,
                                          ),
                                        ),
                                        NotButton(
                                          size: NotButtonSize.sm,
                                          variant: NotButtonVariant.ghost,
                                          label: AppStrings.selectAll,
                                          onPressed: () {
                                            setState(() {
                                              _selectedTaskIds.addAll(
                                                activeColumn.map(
                                                  (task) => task.id,
                                                ),
                                              );
                                            });
                                          },
                                        ),
                                      ],
                                    ),
                                    Divider(
                                      height: 1,
                                      thickness: 1,
                                      color: scheme.outlineVariant.withValues(
                                        alpha: 0.6,
                                      ),
                                    ),
                                    const SizedBox(height: NotSpacing.sm),
                                    Row(
                                      children: [
                                        if (targetMoveProjects.isNotEmpty) ...[
                                          Expanded(
                                            child: NotButton(
                                              size: NotButtonSize.sm,
                                              variant:
                                                  NotButtonVariant.secondary,
                                              icon: LucideIcons.folderInput,
                                              label: AppStrings.bulkMove,
                                              expand: true,
                                              onPressed: () =>
                                                  _bulkMoveToProject(
                                                    targetMoveProjects,
                                                  ),
                                            ),
                                          ),
                                          const SizedBox(width: NotSpacing.xs),
                                        ],
                                        Expanded(
                                          child: NotButton(
                                            size: NotButtonSize.sm,
                                            variant: NotButtonVariant.secondary,
                                            icon: LucideIcons.circleCheck,
                                            label: AppStrings.statusDone,
                                            expand: true,
                                            onPressed: () => _bulkChangeStatus(
                                              TaskStatus.done,
                                            ),
                                          ),
                                        ),
                                        const SizedBox(width: NotSpacing.xs),
                                        Expanded(
                                          child: NotButton(
                                            size: NotButtonSize.sm,
                                            variant:
                                                NotButtonVariant.destructive,
                                            icon: LucideIcons.trash2,
                                            label: AppStrings.delete,
                                            expand: true,
                                            onPressed: _bulkDeleteSelected,
                                          ),
                                        ),
                                      ],
                                    ),
                                  ],
                                ),
                              ),
                            ),
                          Padding(
                            padding: const EdgeInsets.fromLTRB(
                              NotSpacing.lg,
                              NotSpacing.xs,
                              NotSpacing.lg,
                              NotSpacing.md,
                            ),
                            child: NotSegmentedControl<TaskStatus>(
                              selected: _selectedStatus,
                              onChanged: (status) {
                                setState(() => _selectedStatus = status);
                                ref
                                    .read(activeBoardStatusProvider.notifier)
                                    .setStatus(status);
                              },
                              segments: [
                                NotSegment<TaskStatus>(
                                  value: TaskStatus.todo,
                                  label:
                                      '${AppStrings.statusTodo} (${todoTasks.length})',
                                ),
                                NotSegment<TaskStatus>(
                                  value: TaskStatus.doing,
                                  label:
                                      '${AppStrings.statusDoing} (${doingTasks.length})',
                                ),
                                NotSegment<TaskStatus>(
                                  value: TaskStatus.done,
                                  label:
                                      '${AppStrings.statusDone} (${doneTasks.length})',
                                ),
                              ],
                            ),
                          ),
                          if (_selectedStatus == TaskStatus.done &&
                              doneTasks.isNotEmpty)
                            Padding(
                              padding: const EdgeInsets.fromLTRB(
                                NotSpacing.lg,
                                0,
                                NotSpacing.lg,
                                NotSpacing.sm,
                              ),
                              child: Row(
                                children: [
                                  NotButton(
                                    size: NotButtonSize.sm,
                                    variant: NotButtonVariant.ghost,
                                    icon: _doneCollapsed
                                        ? LucideIcons.chevronDown
                                        : LucideIcons.chevronUp,
                                    label: _doneCollapsed
                                        ? AppStrings.expandDone
                                        : AppStrings.collapseDone,
                                    onPressed: () {
                                      setState(
                                        () => _doneCollapsed = !_doneCollapsed,
                                      );
                                    },
                                  ),
                                  const Spacer(),
                                  if (!isReadOnly)
                                    NotButton(
                                      size: NotButtonSize.sm,
                                      variant: NotButtonVariant.outline,
                                      icon: LucideIcons.archive,
                                      label: AppStrings.archiveAllDone,
                                      onPressed: () =>
                                          _archiveAllDone(doneTasks),
                                    ),
                                ],
                              ),
                            ),
                          if (!isReadOnly &&
                              !_isSelectionMode &&
                              activeColumn.isNotEmpty &&
                              !(_selectedStatus == TaskStatus.done &&
                                  _doneCollapsed))
                            Padding(
                              padding: const EdgeInsets.fromLTRB(
                                NotSpacing.lg,
                                0,
                                NotSpacing.lg,
                                NotSpacing.xs,
                              ),
                              child: Align(
                                alignment: Alignment.centerRight,
                                child: NotButton(
                                  size: NotButtonSize.sm,
                                  variant: NotButtonVariant.ghost,
                                  icon: LucideIcons.squareCheck,
                                  label: AppStrings.selectTasks,
                                  onPressed: () =>
                                      _enterSelection(activeColumn.first.id),
                                ),
                              ),
                            ),
                          Expanded(
                            child:
                                _selectedStatus == TaskStatus.done &&
                                    _doneCollapsed
                                ? Padding(
                                    padding: const EdgeInsets.symmetric(
                                      horizontal: NotSpacing.lg,
                                    ),
                                    child: NotCard(
                                      size: NotCardSize.sm,
                                      color: scheme.surfaceContainer,
                                      borderColor: Colors.transparent,
                                      showShadow: false,
                                      onTap: () => setState(
                                        () => _doneCollapsed = false,
                                      ),
                                      child: Row(
                                        children: [
                                          Icon(
                                            LucideIcons.circleCheck,
                                            size: NotIconSize.md,
                                            color: notColors.success,
                                          ),
                                          const SizedBox(width: NotSpacing.sm),
                                          Expanded(
                                            child: Text(
                                              '${doneTasks.length} ${AppStrings.statusDone}',
                                              style: textTheme.titleSmall,
                                            ),
                                          ),
                                          Text(
                                            AppStrings.expandDone,
                                            style: textTheme.labelLarge
                                                ?.copyWith(
                                                  color: scheme.primary,
                                                ),
                                          ),
                                        ],
                                      ),
                                    ),
                                  )
                                : RefreshIndicator(
                                    onRefresh: () =>
                                        ref.read(syncEngineProvider).syncNow(),
                                    child: activeColumn.isEmpty
                                        ? CustomScrollView(
                                            physics:
                                                const AlwaysScrollableScrollPhysics(),
                                            slivers: [
                                              SliverFillRemaining(
                                                hasScrollBody: false,
                                                child: NotEmptyState(
                                                  icon: LucideIcons.kanban,
                                                  mediaVariant:
                                                      NotEmptyMediaVariant.icon,
                                                  title: AppStrings
                                                      .emptyTasksTitle,
                                                  description: AppStrings
                                                      .emptyColumnBody,
                                                  actionLabel: isReadOnly
                                                      ? null
                                                      : AppStrings.addTask,
                                                  onAction: isReadOnly
                                                      ? null
                                                      : () => showAddTaskSheet(
                                                          context,
                                                          projectId:
                                                              widget.projectId,
                                                          initialStatus:
                                                              _selectedStatus,
                                                        ),
                                                ),
                                              ),
                                            ],
                                          )
                                        : ReorderableListView.builder(
                                            buildDefaultDragHandles: false,
                                            physics:
                                                const AlwaysScrollableScrollPhysics(),
                                            padding: EdgeInsets.fromLTRB(
                                              NotSpacing.lg,
                                              0,
                                              NotSpacing.lg,
                                              AppShell.bottomClearance +
                                                  MediaQuery.paddingOf(context)
                                                      .bottom,
                                            ),
                                            itemCount: activeColumn.length,
                                            onReorderItem:
                                                (oldIndex, newIndex) =>
                                                    _reorderColumn(
                                                      activeColumn,
                                                      oldIndex,
                                                      newIndex,
                                                    ),
                                            proxyDecorator:
                                                (child, index, animation) {
                                                  return Material(
                                                    color: Colors.transparent,
                                                    child: child,
                                                  );
                                                },
                                            itemBuilder: (context, index) {
                                              final task = activeColumn[index];
                                              final subtasks =
                                                  subtasksByParent[task.id] ??
                                                  const <Task>[];
                                              final doneSubtasks = subtasks
                                                  .where(
                                                    (subtask) =>
                                                        subtask.status ==
                                                        TaskStatus.done,
                                                  )
                                                  .length;
                                              final showHandle =
                                                  !isReadOnly &&
                                                  activeColumn.length > 1;
                                              return Padding(
                                                key: ValueKey(task.id),
                                                padding: const EdgeInsets.only(
                                                  bottom: NotSpacing.md,
                                                ),
                                                child: TaskCard(
                                                  task: task,
                                                  totalSubtasks:
                                                      subtasks.length,
                                                  doneSubtasks: doneSubtasks,
                                                  linkedNotesCount:
                                                      linkCounts[task.id] ?? 0,
                                                  isReadOnly: isReadOnly,
                                                  isSelectionMode:
                                                      _isSelectionMode,
                                                  isSelected: _selectedTaskIds
                                                      .contains(task.id),
                                                  dragHandle:
                                                      showHandle &&
                                                          !_isSelectionMode
                                                      ? ReorderableDragStartListener(
                                                          index: index,
                                                          child: Semantics(
                                                            container: true,
                                                            label: AppStrings
                                                                .reorderTaskLabel,
                                                            child: SizedBox(
                                                              width: 32,
                                                              height: NotSizes
                                                                  .minTouchTarget,
                                                              child: Center(
                                                                child: Icon(
                                                                  LucideIcons
                                                                      .gripVertical,
                                                                  size:
                                                                      NotIconSize
                                                                          .md,
                                                                  color: scheme
                                                                      .onSurfaceVariant,
                                                                ),
                                                              ),
                                                            ),
                                                          ),
                                                        )
                                                      : null,
                                                  onTap: () {
                                                    if (_isSelectionMode) {
                                                      _toggleSelection(task.id);
                                                      return;
                                                    }
                                                    showTaskDetailSheet(
                                                      context,
                                                      projectId:
                                                          widget.projectId,
                                                      taskId: task.id,
                                                      isReadOnly: isReadOnly,
                                                    );
                                                  },
                                                  onLongPress: () {
                                                    if (_isSelectionMode) {
                                                      _toggleSelection(task.id);
                                                      return;
                                                    }
                                                    showTaskActionsSheet(
                                                      context,
                                                      task: task,
                                                      isReadOnly: isReadOnly,
                                                    );
                                                  },
                                                  onAdvance: isReadOnly
                                                      ? null
                                                      : () => _moveTaskStatus(
                                                          task,
                                                          task.status.next(),
                                                        ),
                                                  onRegress: isReadOnly
                                                      ? null
                                                      : () => _moveTaskStatus(
                                                          task,
                                                          task.status
                                                              .previous(),
                                                        ),
                                                ),
                                              );
                                            },
                                          ),
                                  ),
                          ),
                        ],
                      );
                    },
                  ),
          ),
        ],
      ),
      backgroundColor: scheme.surface,
    );
  }
}
