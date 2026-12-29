import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:intl/intl.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:material_ui/material_ui.dart';

import '../../../core/api/api_error.dart';
import '../../../core/router/app_routes.dart';
import '../../../core/router/app_shell.dart';
import '../../../core/strings/app_strings.dart';
import '../../../core/sync/sync_providers.dart';
import '../../../core/theme/theme.dart';
import '../../../core/widgets/widgets.dart';
import '../../notes/data/note_model.dart';
import '../../notes/providers/notes_providers.dart';
import '../../projects/data/project_model.dart';
import '../../projects/providers/projects_providers.dart';
import '../../search/data/search_repository.dart';
import '../../settings/data/agent_activity_model.dart';
import '../../settings/providers/settings_providers.dart';
import '../../tasks/data/task_model.dart';
import '../../tasks/providers/tasks_providers.dart';
import '../../tasks/ui/task_detail_sheet.dart';
import '../providers/home_search_providers.dart';

String _formatActivityAction(AgentActivityAction action) {
  return switch (action) {
    AgentActivityAction.createTask => AppStrings.agentActionCreateTask,
    AgentActivityAction.updateTask => AppStrings.agentActionUpdateTask,
    AgentActivityAction.createNote => AppStrings.agentActionCreateNote,
    AgentActivityAction.appendToNote => AppStrings.agentActionAppendNote,
    AgentActivityAction.linkTaskNote => AppStrings.agentActionLinkTaskNote,
    AgentActivityAction.unknown => AppStrings.agentLabel,
  };
}

class HomeScreen extends ConsumerStatefulWidget {
  const HomeScreen({super.key, this.onSwitchTab});

  final ValueChanged<int>? onSwitchTab;

  @override
  ConsumerState<HomeScreen> createState() => _HomeScreenState();
}

class _HomeScreenState extends ConsumerState<HomeScreen> {
  final TextEditingController _searchController = TextEditingController();
  Timer? _debounce;
  String _query = '';
  HomeSearchFilter _filter = HomeSearchFilter.all;

  @override
  void dispose() {
    _debounce?.cancel();
    _searchController.dispose();
    super.dispose();
  }

  void _onQueryChanged(String raw) {
    _debounce?.cancel();
    final trimmed = raw.trim();
    setState(() => _query = trimmed);
    if (trimmed.isEmpty) {
      ref.read(homeSearchControllerProvider.notifier).clear();
      return;
    }
    _debounce = Timer(const Duration(milliseconds: 300), () {
      if (!mounted) return;
      unawaited(
        ref
            .read(homeSearchControllerProvider.notifier)
            .search(query: trimmed, filter: _filter),
      );
    });
  }

  void _onFilterChanged(HomeSearchFilter nextFilter) {
    if (_filter == nextFilter) return;
    setState(() => _filter = nextFilter);
    if (_query.isNotEmpty) {
      unawaited(
        ref
            .read(homeSearchControllerProvider.notifier)
            .search(query: _query, filter: nextFilter),
      );
    }
  }

  Future<void> _onRefresh() async {
    ref.invalidate(agentActivityProvider);
    try {
      await ref.read(syncEngineProvider).syncNow();
    } on Object {
      return;
    }
  }

  @override
  Widget build(BuildContext context) {
    final scheme = context.colorScheme;
    final textTheme = context.textTheme;
    final projects =
        ref.watch(projectsStreamProvider(includeArchived: false)).value ??
        const <Project>[];
    final activeTasks =
        ref.watch(activeTasksProvider).value ?? const <ActiveTask>[];
    final recentNotes =
        ref.watch(recentNotesProvider(includeArchivedProjects: false)).value ??
        const <NoteSummary>[];
    final agentActivity =
        ref.watch(agentActivityProvider).value ?? const <AgentActivityItem>[];
    final searchAsync = ref.watch(homeSearchControllerProvider);
    final isSearching = _query.isNotEmpty;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(
            NotSpacing.lg,
            NotSpacing.md,
            NotSpacing.sm,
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
                    AppStrings.navHome,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: textTheme.headlineMedium,
                  ),
                ),
                NotButton(
                  variant: NotButtonVariant.icon,
                  icon: LucideIcons.settings,
                  semanticLabel: AppStrings.settingsTitle,
                  onPressed: () {
                    GoRouter.maybeOf(context)?.push(AppRoutes.settings);
                  },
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
          child: NotSearchBar(
            controller: _searchController,
            hintText: AppStrings.searchGlobalHint,
            onChanged: _onQueryChanged,
          ),
        ),
        if (isSearching) ...[
          Padding(
            padding: const EdgeInsets.fromLTRB(
              NotSpacing.lg,
              0,
              NotSpacing.lg,
              NotSpacing.sm,
            ),
            child: NotFilterBar<HomeSearchFilter>(
              variant: NotFilterVariant.outline,
              selected: _filter,
              onSelected: _onFilterChanged,
              options: const [
                NotFilterOption<HomeSearchFilter>(
                  value: HomeSearchFilter.all,
                  label: AppStrings.filterAll,
                  icon: LucideIcons.layers,
                ),
                NotFilterOption<HomeSearchFilter>(
                  value: HomeSearchFilter.tasks,
                  label: AppStrings.searchFilterTasks,
                  icon: LucideIcons.listTodo,
                ),
                NotFilterOption<HomeSearchFilter>(
                  value: HomeSearchFilter.notes,
                  label: AppStrings.searchFilterNotes,
                  icon: LucideIcons.notebookText,
                ),
              ],
            ),
          ),
          Expanded(
            child: _buildSearchResults(
              context,
              searchAsync: searchAsync,
              scheme: scheme,
              textTheme: textTheme,
            ),
          ),
        ] else
          Expanded(
            child: RefreshIndicator(
              onRefresh: _onRefresh,
              child: ListView(
                physics: const AlwaysScrollableScrollPhysics(),
                padding: EdgeInsets.fromLTRB(
                  NotSpacing.lg,
                  NotSpacing.xs,
                  NotSpacing.lg,
                  AppShell.bottomClearance +
                      MediaQuery.paddingOf(context).bottom,
                ),
                children: [
                  Row(
                    children: [
                      Expanded(
                        child: _StatCard(
                          label: AppStrings.statsActiveLabel,
                          count: activeTasks.length,
                          icon: LucideIcons.clock,
                          onTap: () => widget.onSwitchTab?.call(2),
                        ),
                      ),
                      const SizedBox(width: NotSpacing.sm),
                      Expanded(
                        child: _StatCard(
                          label: AppStrings.statsProjectsLabel,
                          count: projects.length,
                          icon: LucideIcons.folderKanban,
                          onTap: () => widget.onSwitchTab?.call(1),
                        ),
                      ),
                      const SizedBox(width: NotSpacing.sm),
                      Expanded(
                        child: _StatCard(
                          label: AppStrings.statsNotesLabel,
                          count: recentNotes.length,
                          icon: LucideIcons.notebookPen,
                          onTap: () => widget.onSwitchTab?.call(3),
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: NotSpacing.xl),
                  _SectionRow(
                    title: AppStrings.homeInProgressTitle,
                    actionLabel: activeTasks.isNotEmpty
                        ? AppStrings.seeAll
                        : null,
                    onAction: () => widget.onSwitchTab?.call(2),
                  ),
                  const SizedBox(height: NotSpacing.sm),
                  if (activeTasks.isEmpty)
                    const NotCard(
                      size: NotCardSize.sm,
                      child: NotEmptyState(
                        icon: LucideIcons.listChecks,
                        mediaVariant: NotEmptyMediaVariant.icon,
                        title: AppStrings.emptyActiveTitle,
                        description: AppStrings.emptyActiveBody,
                      ),
                    )
                  else
                    for (final activeTask in activeTasks.take(4)) ...[
                      NotCard(
                        size: NotCardSize.sm,
                        onTap: () => showTaskDetailSheet(
                          context,
                          projectId: activeTask.task.projectId,
                          taskId: activeTask.task.id,
                        ),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              activeTask.task.title,
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: textTheme.titleSmall,
                            ),
                            const SizedBox(height: NotSpacing.xs),
                            Wrap(
                              spacing: NotSpacing.xs,
                              runSpacing: NotSpacing.xs,
                              children: [
                                NotBadge(
                                  label: activeTask.projectName,
                                  icon: LucideIcons.folder,
                                  variant: NotBadgeVariant.neutral,
                                ),
                                if (activeTask.task.createdBy == 'agent')
                                  NotBadge(
                                    label:
                                        activeTask.task.createdByLabel ??
                                        AppStrings.agentLabel,
                                    icon: LucideIcons.bot,
                                    variant: NotBadgeVariant.agent,
                                  ),
                              ],
                            ),
                          ],
                        ),
                      ),
                      const SizedBox(height: NotSpacing.sm),
                    ],
                  const SizedBox(height: NotSpacing.lg),
                  _SectionRow(
                    title: AppStrings.homeRecentNotesTitle,
                    actionLabel: recentNotes.isNotEmpty
                        ? AppStrings.seeAll
                        : null,
                    onAction: () => widget.onSwitchTab?.call(3),
                  ),
                  const SizedBox(height: NotSpacing.sm),
                  if (recentNotes.isEmpty)
                    const NotCard(
                      size: NotCardSize.sm,
                      child: NotEmptyState(
                        icon: LucideIcons.notebookText,
                        mediaVariant: NotEmptyMediaVariant.icon,
                        title: AppStrings.emptyNotesTitle,
                        description: AppStrings.emptyNotesBody,
                      ),
                    )
                  else
                    for (final note in recentNotes.take(4)) ...[
                      NotCard(
                        size: NotCardSize.sm,
                        onTap: () {
                          GoRouter.maybeOf(context)
                              ?.push(AppRoutes.noteDetail(note.id));
                        },
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Row(
                              children: [
                                if (note.pinnedAt != null) ...[
                                  Icon(
                                    LucideIcons.pin,
                                    size: NotIconSize.xs,
                                    color: scheme.primary,
                                  ),
                                  const SizedBox(width: NotSpacing.xs),
                                ],
                                Expanded(
                                  child: Text(
                                    note.title,
                                    maxLines: 1,
                                    overflow: TextOverflow.ellipsis,
                                    style: textTheme.titleSmall,
                                  ),
                                ),
                              ],
                            ),
                            if (note.bodyPreview.trim().isNotEmpty) ...[
                              const SizedBox(height: NotSpacing.xxs),
                              Text(
                                note.bodyPreview.trim(),
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: textTheme.bodySmall?.copyWith(
                                  color: scheme.onSurfaceVariant,
                                ),
                              ),
                            ],
                          ],
                        ),
                      ),
                      const SizedBox(height: NotSpacing.sm),
                    ],
                  if (agentActivity.isNotEmpty) ...[
                    const SizedBox(height: NotSpacing.lg),
                    _SectionRow(
                      title: AppStrings.homeRecentAgentActivityTitle,
                      actionLabel: AppStrings.seeAll,
                      onAction: () {
                        GoRouter.maybeOf(context)
                            ?.push(AppRoutes.agentActivity);
                      },
                    ),
                    const SizedBox(height: NotSpacing.sm),
                    for (final entry in agentActivity.take(3)) ...[
                      NotCard(
                        size: NotCardSize.sm,
                        onTap: () {
                          GoRouter.maybeOf(context)
                              ?.push(AppRoutes.agentActivity);
                        },
                        child: Row(
                          children: [
                            Icon(
                              LucideIcons.bot,
                              size: NotIconSize.sm,
                              color: scheme.onSurfaceVariant,
                            ),
                            const SizedBox(width: NotSpacing.sm),
                            Expanded(
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Text(
                                    _formatActivityAction(entry.action),
                                    maxLines: 1,
                                    overflow: TextOverflow.ellipsis,
                                    style: textTheme.titleSmall,
                                  ),
                                  Text(
                                    DateFormat.MMMd().add_Hm().format(
                                      entry.createdAt.toLocal(),
                                    ),
                                    style: textTheme.bodySmall?.copyWith(
                                      color: scheme.onSurfaceVariant,
                                    ),
                                  ),
                                ],
                              ),
                            ),
                          ],
                        ),
                      ),
                      const SizedBox(height: NotSpacing.sm),
                    ],
                  ],
                ],
              ),
            ),
          ),
      ],
    );
  }

  Widget _buildSearchResults(
    BuildContext context, {
    required AsyncValue<List<SearchResultItem>> searchAsync,
    required ColorScheme scheme,
    required TextTheme textTheme,
  }) {
    return searchAsync.when(
      loading: () => const Center(child: CircularProgressIndicator()),
      error: (error, _) => NotEmptyState(
        icon: error is NetworkError
            ? LucideIcons.wifiOff
            : LucideIcons.circleAlert,
        mediaVariant: NotEmptyMediaVariant.icon,
        title: AppStrings.errorLoadSearch,
        description: error is ApiError
            ? error.message
            : AppStrings.errorLoadSearch,
        actionLabel: AppStrings.retry,
        onAction: () {
          unawaited(
            ref
                .read(homeSearchControllerProvider.notifier)
                .search(query: _query, filter: _filter),
          );
        },
      ),
      data: (results) {
        if (results.isEmpty) {
          return const NotEmptyState(
            icon: LucideIcons.searchX,
            mediaVariant: NotEmptyMediaVariant.icon,
            title: AppStrings.noSearchResultsTitle,
            description: AppStrings.noSearchResultsBody,
          );
        }
        return ListView.separated(
          padding: EdgeInsets.fromLTRB(
            NotSpacing.lg,
            NotSpacing.xs,
            NotSpacing.lg,
            AppShell.bottomClearance + MediaQuery.paddingOf(context).bottom,
          ),
          itemCount: results.length,
          separatorBuilder: (_, _) => const SizedBox(height: NotSpacing.sm),
          itemBuilder: (context, index) {
            final item = results[index];
            final isTask = item.entityType == SearchEntityType.task;
            return NotCard(
              size: NotCardSize.sm,
              onTap: () {
                final router = GoRouter.maybeOf(context);
                if (isTask) {
                  router?.push(AppRoutes.projectBoard(item.projectId));
                } else {
                  router?.push(AppRoutes.noteDetail(item.id));
                }
              },
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Wrap(
                    spacing: NotSpacing.xs,
                    runSpacing: NotSpacing.xs,
                    children: [
                      NotBadge(
                        label: isTask
                            ? AppStrings.quickCaptureTypeTask
                            : AppStrings.quickCaptureTypeNote,
                        icon: isTask
                            ? LucideIcons.listTodo
                            : LucideIcons.notebookText,
                        variant: NotBadgeVariant.outline,
                      ),
                      if (item.projectName.isNotEmpty)
                        NotBadge(
                          label: item.projectName,
                          icon: LucideIcons.folder,
                          variant: NotBadgeVariant.neutral,
                        ),
                    ],
                  ),
                  const SizedBox(height: NotSpacing.sm),
                  Text(item.title, style: textTheme.titleSmall),
                  if (item.preview.trim().isNotEmpty) ...[
                    const SizedBox(height: NotSpacing.xxs),
                    Text(
                      item.preview.trim(),
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                      style: textTheme.bodySmall?.copyWith(
                        color: scheme.onSurfaceVariant,
                      ),
                    ),
                  ],
                ],
              ),
            );
          },
        );
      },
    );
  }
}

class _StatCard extends StatelessWidget {
  const _StatCard({
    required this.label,
    required this.count,
    required this.icon,
    required this.onTap,
  });

  final String label;
  final int count;
  final IconData icon;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final scheme = context.colorScheme;
    final textTheme = context.textTheme;
    return NotCard(
      size: NotCardSize.sm,
      onTap: onTap,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Icon(icon, size: NotIconSize.sm, color: scheme.primary),
          const SizedBox(height: NotSpacing.xs),
          Text('$count', style: textTheme.titleLarge),
          Text(
            label,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: textTheme.bodySmall?.copyWith(
              color: scheme.onSurfaceVariant,
            ),
          ),
        ],
      ),
    );
  }
}

class _SectionRow extends StatelessWidget {
  const _SectionRow({required this.title, this.actionLabel, this.onAction});

  final String title;
  final String? actionLabel;
  final VoidCallback? onAction;

  @override
  Widget build(BuildContext context) {
    final textTheme = context.textTheme;
    return Row(
      children: [
        Expanded(child: Text(title, style: textTheme.titleMedium)),
        if (actionLabel != null && onAction != null)
          NotButton(
            label: actionLabel!,
            size: NotButtonSize.sm,
            variant: NotButtonVariant.link,
            onPressed: onAction,
          ),
      ],
    );
  }
}
