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

                      return Column(
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: [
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
                          Expanded(
                            child: RefreshIndicator(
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
                                            title: AppStrings.emptyTasksTitle,
                                            description:
                                                AppStrings.emptyColumnBody,
                                            actionLabel: isReadOnly
                                                ? null
                                                : AppStrings.addTask,
                                            onAction: isReadOnly
                                                ? null
                                                : () => showAddTaskSheet(
                                                    context,
                                                    projectId: widget.projectId,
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
                                      onReorderItem: (oldIndex, newIndex) =>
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
                                            totalSubtasks: subtasks.length,
                                            doneSubtasks: doneSubtasks,
                                            linkedNotesCount:
                                                linkCounts[task.id] ?? 0,
                                            isReadOnly: isReadOnly,
                                            dragHandle: showHandle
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
                                                                NotIconSize.md,
                                                            color: scheme
                                                                .onSurfaceVariant,
                                                          ),
                                                        ),
                                                      ),
                                                    ),
                                                  )
                                                : null,
                                            onTap: () => showTaskDetailSheet(
                                              context,
                                              projectId: widget.projectId,
                                              taskId: task.id,
                                              isReadOnly: isReadOnly,
                                            ),
                                            onLongPress: () =>
                                                showTaskActionsSheet(
                                                  context,
                                                  task: task,
                                                  isReadOnly: isReadOnly,
                                                ),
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
                                                    task.status.previous(),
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
