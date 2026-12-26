import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:material_ui/material_ui.dart';

import '../../../core/router/app_routes.dart';
import '../../../core/router/app_shell.dart';
import '../../../core/strings/app_strings.dart';
import '../../../core/sync/sync_providers.dart';
import '../../../core/theme/theme.dart';
import '../../../core/widgets/widgets.dart';
import '../data/task_model.dart';
import '../providers/tasks_providers.dart';
import 'quick_capture_sheet.dart';
import 'task_actions_sheet.dart';
import 'task_card.dart';
import 'task_detail_sheet.dart';

enum _ActiveCreatorFilter { all, human, agent }

class _ProjectTaskGroup {
  const _ProjectTaskGroup({
    required this.projectId,
    required this.projectName,
    required this.projectIcon,
    required this.tasks,
  });

  final String projectId;
  final String projectName;
  final String? projectIcon;
  final List<ActiveTask> tasks;
}

class ActiveTasksScreen extends ConsumerStatefulWidget {
  const ActiveTasksScreen({super.key});

  @override
  ConsumerState<ActiveTasksScreen> createState() => _ActiveTasksScreenState();
}

class _ActiveTasksScreenState extends ConsumerState<ActiveTasksScreen> {
  final TextEditingController _searchController = TextEditingController();
  final Set<String> _movingTaskIds = <String>{};
  _ActiveCreatorFilter _filter = _ActiveCreatorFilter.all;
  String _query = '';

  @override
  void dispose() {
    _searchController.dispose();
    super.dispose();
  }

  String _statusLabel(TaskStatus status) {
    return switch (status) {
      TaskStatus.todo => AppStrings.statusTodo,
      TaskStatus.doing => AppStrings.statusDoing,
      TaskStatus.done => AppStrings.statusDone,
    };
  }

  List<ActiveTask> _applyFilters(List<ActiveTask> items) {
    final normalizedQuery = _query.trim().toLowerCase();
    return items.where((item) {
      final matchesFilter = switch (_filter) {
        _ActiveCreatorFilter.all => true,
        _ActiveCreatorFilter.human => item.task.createdBy != 'agent',
        _ActiveCreatorFilter.agent => item.task.createdBy == 'agent',
      };
      if (!matchesFilter) {
        return false;
      }
      if (normalizedQuery.isEmpty) {
        return true;
      }
      return item.task.title.toLowerCase().contains(normalizedQuery) ||
          item.task.description.toLowerCase().contains(normalizedQuery) ||
          item.projectName.toLowerCase().contains(normalizedQuery);
    }).toList();
  }

  List<_ProjectTaskGroup> _groupByProject(List<ActiveTask> items) {
    final order = <String>[];
    final grouped = <String, List<ActiveTask>>{};
    final names = <String, String>{};
    final icons = <String, String?>{};

    for (final item in items) {
      final projectId = item.task.projectId;
      if (!grouped.containsKey(projectId)) {
        order.add(projectId);
        grouped[projectId] = <ActiveTask>[];
        names[projectId] = item.projectName;
        icons[projectId] = item.projectIcon;
      }
      grouped[projectId]!.add(item);
    }

    return order
        .map(
          (projectId) => _ProjectTaskGroup(
            projectId: projectId,
            projectName: names[projectId]!,
            projectIcon: icons[projectId],
            tasks: grouped[projectId]!,
          ),
        )
        .toList();
  }

  void _clearFilters() {
    _searchController.clear();
    setState(() {
      _query = '';
      _filter = _ActiveCreatorFilter.all;
    });
  }

  Future<void> _moveTaskStatus(Task task, TaskStatus targetStatus) async {
    if (_movingTaskIds.contains(task.id)) {
      return;
    }
    final messenger = ScaffoldMessenger.maybeOf(context);
    final controller = ref.read(tasksControllerProvider.notifier);
    final previousStatus = task.status;
    if (targetStatus == previousStatus) {
      return;
    }
    _movingTaskIds.add(task.id);

    try {
      await controller.updateTask(taskId: task.id, status: targetStatus);
    } on Object {
      _movingTaskIds.remove(task.id);
      if (messenger != null && messenger.mounted) {
        messenger
          ..hideCurrentSnackBar()
          ..showSnackBar(
            const SnackBar(content: Text(AppStrings.errorUnknown)),
          );
      }
      return;
    }
    _movingTaskIds.remove(task.id);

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

  Widget _buildProjectIcon(BuildContext context, String? icon) {
    final trimmed = icon?.trim() ?? '';
    if (trimmed.isNotEmpty) {
      return Text(trimmed, style: context.textTheme.titleSmall);
    }
    return Icon(
      LucideIcons.folderKanban,
      size: NotIconSize.sm,
      color: context.colorScheme.onSurfaceVariant,
    );
  }

  Widget _buildGroupHeader(BuildContext context, _ProjectTaskGroup group) {
    final scheme = context.colorScheme;
    final textTheme = context.textTheme;
    return Semantics(
      button: true,
      container: true,
      hint: AppStrings.openProjectBoardLabel,
      child: InkWell(
        borderRadius: BorderRadius.circular(NotRadius.lg),
        onTap: () {
          GoRouter.maybeOf(context)
              ?.go(AppRoutes.projectBoard(group.projectId));
        },
        child: ConstrainedBox(
          constraints: const BoxConstraints(minHeight: NotSizes.minTouchTarget),
          child: Padding(
            padding: const EdgeInsets.symmetric(vertical: NotSpacing.xs),
            child: Row(
              children: [
                _buildProjectIcon(context, group.projectIcon),
                const SizedBox(width: NotSpacing.sm),
                Expanded(
                  child: Text(
                    group.projectName,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: textTheme.titleSmall?.copyWith(
                      color: scheme.onSurface,
                    ),
                  ),
                ),
                const SizedBox(width: NotSpacing.sm),
                NotBadge(
                  label: '${group.tasks.length}',
                  variant: NotBadgeVariant.neutral,
                ),
                const SizedBox(width: NotSpacing.xs),
                Icon(
                  LucideIcons.chevronRight,
                  size: NotIconSize.sm,
                  color: scheme.onSurfaceVariant,
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final activeAsync = ref.watch(activeTasksProvider);
    final subtaskCounts =
        ref.watch(allSubtaskCountsProvider).value ??
        const <String, ({int total, int done})>{};
    final linkCounts =
        ref.watch(allTaskLinkCountsProvider).value ?? const <String, int>{};
    final totalCount = activeAsync.hasError
        ? 0
        : (activeAsync.value?.length ?? 0);

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(
            NotSpacing.lg,
            NotSpacing.md,
            NotSpacing.lg,
            NotSpacing.sm,
          ),
          child: ConstrainedBox(
            constraints: const BoxConstraints(
              minHeight: NotSizes.minTouchTarget,
            ),
            child: Row(
              children: [
                const NotBrandMark(size: 28, withBackground: true),
                const SizedBox(width: NotSpacing.sm),
                Expanded(
                  child: Text(
                    AppStrings.navActive,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: context.textTheme.headlineMedium,
                  ),
                ),
                if (totalCount > 0) ...[
                  const SizedBox(width: NotSpacing.sm),
                  NotBadge(
                    icon: LucideIcons.clock,
                    label: '$totalCount',
                    variant: NotBadgeVariant.doing,
                  ),
                ],
              ],
            ),
          ),
        ),
        Expanded(
          child: activeAsync.when(
            loading: () => const Center(child: CircularProgressIndicator()),
            error: (_, _) => NotEmptyState(
              icon: LucideIcons.circleAlert,
              mediaVariant: NotEmptyMediaVariant.icon,
              title: AppStrings.errorUnknown,
              description: AppStrings.errorLoadTasks,
              actionLabel: AppStrings.retry,
              onAction: () {
                ref.invalidate(activeTasksProvider);
              },
            ),
            data: (allActive) {
              if (allActive.isEmpty) {
                return NotEmptyState(
                  icon: LucideIcons.listChecks,
                  mediaVariant: NotEmptyMediaVariant.icon,
                  title: AppStrings.emptyActiveTitle,
                  description: AppStrings.emptyActiveBody,
                  actionLabel: AppStrings.addTask,
                  onAction: () => showQuickCaptureSheet(context),
                );
              }

              final filtered = _applyFilters(allActive);
              final groups = _groupByProject(filtered);

              return Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Padding(
                    padding: const EdgeInsets.fromLTRB(
                      NotSpacing.lg,
                      NotSpacing.xs,
                      NotSpacing.lg,
                      NotSpacing.sm,
                    ),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        NotSearchBar(
                          controller: _searchController,
                          onChanged: (value) {
                            setState(() => _query = value);
                          },
                          onClear: () {
                            setState(() => _query = '');
                          },
                        ),
                        const SizedBox(height: NotSpacing.sm),
                        NotFilterBar<_ActiveCreatorFilter>(
                          variant: NotFilterVariant.outline,
                          selected: _filter,
                          onSelected: (value) {
                            setState(() => _filter = value);
                          },
                          options: const [
                            NotFilterOption<_ActiveCreatorFilter>(
                              value: _ActiveCreatorFilter.all,
                              label: AppStrings.filterAll,
                              icon: LucideIcons.layers,
                            ),
                            NotFilterOption<_ActiveCreatorFilter>(
                              value: _ActiveCreatorFilter.human,
                              label: AppStrings.filterHuman,
                              icon: LucideIcons.user,
                            ),
                            NotFilterOption<_ActiveCreatorFilter>(
                              value: _ActiveCreatorFilter.agent,
                              label: AppStrings.filterAgent,
                              icon: LucideIcons.bot,
                            ),
                          ],
                        ),
                      ],
                    ),
                  ),
                  Expanded(
                    child: RefreshIndicator(
                      onRefresh: () => ref.read(syncEngineProvider).syncNow(),
                      child: CustomScrollView(
                        physics: const AlwaysScrollableScrollPhysics(),
                        slivers: [
                          if (groups.isEmpty)
                            SliverFillRemaining(
                              hasScrollBody: false,
                              child: NotEmptyState(
                                icon: LucideIcons.searchX,
                                mediaVariant: NotEmptyMediaVariant.icon,
                                title: AppStrings.noMatchingTasksTitle,
                                description: AppStrings.noMatchingTasksBody,
                                actionLabel: AppStrings.clearFilters,
                                onAction: _clearFilters,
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
                                itemCount: groups.length,
                                separatorBuilder: (_, _) =>
                                    const SizedBox(height: NotSpacing.lg),
                                itemBuilder: (context, index) {
                                  final group = groups[index];
                                  return Column(
                                    crossAxisAlignment:
                                        CrossAxisAlignment.stretch,
                                    children: [
                                      _buildGroupHeader(context, group),
                                      const SizedBox(height: NotSpacing.xs),
                                      for (
                                        var taskIndex = 0;
                                        taskIndex < group.tasks.length;
                                        taskIndex++
                                      ) ...[
                                        if (taskIndex > 0)
                                          const SizedBox(height: NotSpacing.md),
                                        Builder(
                                          builder: (context) {
                                            final item = group.tasks[taskIndex];
                                            final task = item.task;
                                            final subtasks =
                                                subtaskCounts[task.id];
                                            return TaskCard(
                                              task: task,
                                              totalSubtasks:
                                                  subtasks?.total ?? 0,
                                              doneSubtasks: subtasks?.done ?? 0,
                                              linkedNotesCount:
                                                  linkCounts[task.id] ?? 0,
                                              onTap: () => showTaskDetailSheet(
                                                context,
                                                projectId: task.projectId,
                                                taskId: task.id,
                                              ),
                                              onLongPress: () =>
                                                  showTaskActionsSheet(
                                                    context,
                                                    task: task,
                                                  ),
                                              onAdvance: () => _moveTaskStatus(
                                                task,
                                                TaskStatus.done,
                                              ),
                                              onRegress: () => _moveTaskStatus(
                                                task,
                                                TaskStatus.todo,
                                              ),
                                            );
                                          },
                                        ),
                                      ],
                                    ],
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
          ),
        ),
      ],
    );
  }
}
