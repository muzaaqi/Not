import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:material_ui/material_ui.dart';

import '../../../core/strings/app_strings.dart';
import '../../../core/sync/sync_providers.dart';
import '../../../core/theme/theme.dart';
import '../../../core/widgets/widgets.dart';
import '../../projects/data/project_model.dart';
import '../../projects/providers/projects_providers.dart';
import '../../projects/ui/project_actions_sheet.dart';
import '../data/task_model.dart';
import '../providers/tasks_providers.dart';
import 'quick_capture_sheet.dart';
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
  TaskStatus _selectedStatus = TaskStatus.todo;
  final Set<String> _advancingTaskIds = <String>{};

  String _statusLabel(TaskStatus status) {
    return switch (status) {
      TaskStatus.todo => AppStrings.statusTodo,
      TaskStatus.doing => AppStrings.statusDoing,
      TaskStatus.done => AppStrings.statusDone,
    };
  }

  Future<void> _advanceTask(Task task) async {
    if (_advancingTaskIds.contains(task.id)) {
      return;
    }
    final messenger = ScaffoldMessenger.maybeOf(context);
    final controller = ref.read(tasksControllerProvider.notifier);
    final previousStatus = task.status;
    final nextStatus = previousStatus.next();
    if (nextStatus == previousStatus) {
      return;
    }
    _advancingTaskIds.add(task.id);

    try {
      await controller.advanceStatus(task.id);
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
            '${AppStrings.movedToStatus} ${_statusLabel(nextStatus)}',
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
      body: tasksAsync.when(
        loading: () => const Center(child: CircularProgressIndicator()),
        error: (_, _) => NotEmptyState(
          icon: LucideIcons.circleAlert,
          mediaVariant: NotEmptyMediaVariant.icon,
          title: AppStrings.errorUnknown,
          description: AppStrings.errorLoadProjects,
          actionLabel: AppStrings.retry,
          onAction: () =>
              ref.invalidate(projectTasksProvider(widget.projectId)),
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
                  NotSpacing.md,
                ),
                child: NotSegmentedControl<TaskStatus>(
                  selected: _selectedStatus,
                  onChanged: (status) {
                    setState(() => _selectedStatus = status);
                  },
                  segments: [
                    NotSegment<TaskStatus>(
                      value: TaskStatus.todo,
                      label: '${AppStrings.statusTodo} (${todoTasks.length})',
                    ),
                    NotSegment<TaskStatus>(
                      value: TaskStatus.doing,
                      label: '${AppStrings.statusDoing} (${doingTasks.length})',
                    ),
                    NotSegment<TaskStatus>(
                      value: TaskStatus.done,
                      label: '${AppStrings.statusDone} (${doneTasks.length})',
                    ),
                  ],
                ),
              ),
              Expanded(
                child: RefreshIndicator(
                  onRefresh: () => ref.read(syncEngineProvider).syncNow(),
                  child: activeColumn.isEmpty
                      ? CustomScrollView(
                          physics: const AlwaysScrollableScrollPhysics(),
                          slivers: [
                            SliverFillRemaining(
                              hasScrollBody: false,
                              child: NotEmptyState(
                                icon: LucideIcons.kanban,
                                mediaVariant: NotEmptyMediaVariant.icon,
                                title: AppStrings.emptyTasksTitle,
                                description: AppStrings.emptyColumnBody,
                                actionLabel: isReadOnly
                                    ? null
                                    : AppStrings.addTask,
                                onAction: isReadOnly
                                    ? null
                                    : () => showQuickCaptureSheet(
                                        context,
                                        initialProjectId: widget.projectId,
                                      ),
                              ),
                            ),
                          ],
                        )
                      : ListView.separated(
                          physics: const AlwaysScrollableScrollPhysics(),
                          padding: const EdgeInsets.fromLTRB(
                            NotSpacing.lg,
                            0,
                            NotSpacing.lg,
                            NotSpacing.xl,
                          ),
                          itemCount: activeColumn.length,
                          separatorBuilder: (_, _) =>
                              const SizedBox(height: NotSpacing.md),
                          itemBuilder: (context, index) {
                            final task = activeColumn[index];
                            final subtasks =
                                subtasksByParent[task.id] ?? const <Task>[];
                            final doneSubtasks = subtasks
                                .where(
                                  (subtask) =>
                                      subtask.status == TaskStatus.done,
                                )
                                .length;
                            return TaskCard(
                              task: task,
                              totalSubtasks: subtasks.length,
                              doneSubtasks: doneSubtasks,
                              linkedNotesCount: linkCounts[task.id] ?? 0,
                              isReadOnly: isReadOnly,
                              onTap: () => showTaskDetailSheet(
                                context,
                                projectId: widget.projectId,
                                taskId: task.id,
                                isReadOnly: isReadOnly,
                              ),
                              onLongPress: () => showTaskActionsSheet(
                                context,
                                task: task,
                                isReadOnly: isReadOnly,
                              ),
                              onAdvance: isReadOnly
                                  ? null
                                  : () => _advanceTask(task),
                            );
                          },
                        ),
                ),
              ),
            ],
          );
        },
      ),
      backgroundColor: scheme.surface,
    );
  }
}
