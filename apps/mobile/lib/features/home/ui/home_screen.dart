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
import '../../notes/ui/note_card.dart';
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
    AgentActivityAction.createProject => AppStrings.agentActionCreateProject,
    AgentActivityAction.updateProject => AppStrings.agentActionUpdateProject,
    AgentActivityAction.deleteProject => AppStrings.agentActionDeleteProject,
    AgentActivityAction.createTask => AppStrings.agentActionCreateTask,
    AgentActivityAction.updateTask => AppStrings.agentActionUpdateTask,
    AgentActivityAction.moveTask => AppStrings.agentActionMoveTask,
    AgentActivityAction.duplicateTask => AppStrings.agentActionDuplicateTask,
    AgentActivityAction.reorderTasks => AppStrings.agentActionReorderTasks,
    AgentActivityAction.deleteTask => AppStrings.agentActionDeleteTask,
    AgentActivityAction.createNote => AppStrings.agentActionCreateNote,
    AgentActivityAction.updateNote => AppStrings.agentActionUpdateNote,
    AgentActivityAction.appendToNote => AppStrings.agentActionAppendNote,
    AgentActivityAction.moveNote => AppStrings.agentActionMoveNote,
    AgentActivityAction.restoreNoteRevision =>
      AppStrings.agentActionRestoreNoteRevision,
    AgentActivityAction.deleteNote => AppStrings.agentActionDeleteNote,
    AgentActivityAction.linkTaskNote => AppStrings.agentActionLinkTaskNote,
    AgentActivityAction.unlinkTaskNote => AppStrings.agentActionUnlinkTaskNote,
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
    final notColors = context.notColors;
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

    final visibleActiveTasks = activeTasks.take(3).toList();
    final visibleNotes = recentNotes.take(4).toList();
    final visibleActivities = agentActivity.take(3).toList();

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
              projects: projects,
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
                  IntrinsicHeight(
                    child: Row(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        Expanded(
                          flex: 5,
                          child: _HeroStatTile(
                            label: AppStrings.statsActiveLabel,
                            count: activeTasks.length,
                            icon: LucideIcons.clock,
                            backgroundColor: notColors.tile1,
                            foregroundColor: notColors.tileForeground,
                            onTap: () => widget.onSwitchTab?.call(2),
                          ),
                        ),
                        const SizedBox(width: NotSpacing.sm),
                        Expanded(
                          flex: 5,
                          child: Column(
                            children: [
                              Expanded(
                                child: _CompactStatTile(
                                  label: AppStrings.statsProjectsLabel,
                                  count: projects.length,
                                  icon: LucideIcons.folderKanban,
                                  backgroundColor: notColors.tile2,
                                  foregroundColor: notColors.tileForeground,
                                  onTap: () => widget.onSwitchTab?.call(1),
                                ),
                              ),
                              const SizedBox(height: NotSpacing.sm),
                              Expanded(
                                child: _CompactStatTile(
                                  label: AppStrings.statsNotesLabel,
                                  count: recentNotes.length,
                                  icon: LucideIcons.notebookPen,
                                  backgroundColor: notColors.tile3,
                                  foregroundColor: notColors.tileForeground,
                                  onTap: () => widget.onSwitchTab?.call(3),
                                ),
                              ),
                            ],
                          ),
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(height: NotSpacing.xl),
                  _SectionRow(
                    title: AppStrings.homeInProgressTitle,
                    actionLabel: activeTasks.isNotEmpty
                        ? AppStrings.seeAll
                        : null,
                    onAction: () => widget.onSwitchTab?.call(2),
                  ),
                  const SizedBox(height: NotSpacing.xs),
                  if (visibleActiveTasks.isEmpty)
                    NotCard(
                      size: NotCardSize.sm,
                      color: scheme.surfaceContainer,
                      borderColor: Colors.transparent,
                      showShadow: false,
                      child: const NotEmptyState(
                        icon: LucideIcons.listChecks,
                        mediaVariant: NotEmptyMediaVariant.icon,
                        title: AppStrings.emptyActiveTitle,
                        description: AppStrings.emptyActiveBody,
                      ),
                    )
                  else
                    for (
                      var index = 0;
                      index < visibleActiveTasks.length;
                      index++
                    ) ...[
                      _ActiveTaskPreviewCard(
                        activeTask: visibleActiveTasks[index],
                        onTap: () => showTaskDetailSheet(
                          context,
                          projectId: visibleActiveTasks[index].task.projectId,
                          taskId: visibleActiveTasks[index].task.id,
                        ),
                      ),
                      if (index < visibleActiveTasks.length - 1)
                        const SizedBox(height: NotSpacing.sm),
                    ],
                  const SizedBox(height: NotSpacing.xl),
                  _SectionRow(
                    title: AppStrings.homeRecentNotesTitle,
                    actionLabel: recentNotes.isNotEmpty
                        ? AppStrings.seeAll
                        : null,
                    onAction: () => widget.onSwitchTab?.call(3),
                  ),
                  const SizedBox(height: NotSpacing.xs),
                  if (visibleNotes.isEmpty)
                    NotCard(
                      size: NotCardSize.sm,
                      color: scheme.surfaceContainer,
                      borderColor: Colors.transparent,
                      showShadow: false,
                      child: const NotEmptyState(
                        icon: LucideIcons.notebookText,
                        mediaVariant: NotEmptyMediaVariant.icon,
                        title: AppStrings.emptyNotesTitle,
                        description: AppStrings.emptyNotesBody,
                      ),
                    )
                  else
                    NotCard(
                      color: scheme.surfaceContainer,
                      borderColor: scheme.outlineVariant.withValues(alpha: 0.6),
                      showShadow: false,
                      padding: EdgeInsets.zero,
                      child: Column(
                        children: [
                          for (
                            var index = 0;
                            index < visibleNotes.length;
                            index++
                          ) ...[
                            _GroupedNoteRow(
                              note: visibleNotes[index],
                              onTap: () {
                                GoRouter.maybeOf(context)?.push(
                                  AppRoutes.noteDetail(visibleNotes[index].id),
                                );
                              },
                            ),
                            if (index < visibleNotes.length - 1)
                              Divider(
                                height: 1,
                                thickness: 1,
                                indent: NotSpacing.lg,
                                endIndent: NotSpacing.lg,
                                color: scheme.outlineVariant.withValues(
                                  alpha: 0.6,
                                ),
                              ),
                          ],
                        ],
                      ),
                    ),
                  if (visibleActivities.isNotEmpty) ...[
                    const SizedBox(height: NotSpacing.xl),
                    _SectionRow(
                      title: AppStrings.homeRecentAgentActivityTitle,
                      actionLabel: AppStrings.seeAll,
                      onAction: () {
                        GoRouter.maybeOf(context)
                            ?.push(AppRoutes.agentActivity);
                      },
                    ),
                    const SizedBox(height: NotSpacing.xs),
                    NotCard(
                      color: notColors.agentSoft,
                      borderColor: Colors.transparent,
                      showShadow: false,
                      padding: EdgeInsets.zero,
                      child: Column(
                        children: [
                          for (
                            var index = 0;
                            index < visibleActivities.length;
                            index++
                          ) ...[
                            _GroupedActivityRow(
                              entry: visibleActivities[index],
                              foregroundColor: notColors.agentSoftForeground,
                              onTap: () {
                                GoRouter.maybeOf(context)
                                    ?.push(AppRoutes.agentActivity);
                              },
                            ),
                            if (index < visibleActivities.length - 1)
                              Divider(
                                height: 1,
                                thickness: 1,
                                indent: NotSpacing.lg,
                                endIndent: NotSpacing.lg,
                                color: notColors.agentSoftForeground.withValues(
                                  alpha: 0.14,
                                ),
                              ),
                          ],
                        ],
                      ),
                    ),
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
    required List<Project> projects,
    required ColorScheme scheme,
    required TextTheme textTheme,
  }) {
    final normalizedQuery = _query.trim().toLowerCase();
    final matchedProjects = _filter == HomeSearchFilter.all
        ? projects
              .where(
                (project) =>
                    project.name.toLowerCase().contains(normalizedQuery),
              )
              .toList()
        : const <Project>[];

    return searchAsync.when(
      loading: () => matchedProjects.isEmpty
          ? const Center(child: CircularProgressIndicator())
          : _buildProjectAndResultList(
              context,
              matchedProjects: matchedProjects,
              results: const <SearchResultItem>[],
              scheme: scheme,
              textTheme: textTheme,
            ),
      error: (error, _) => matchedProjects.isNotEmpty
          ? _buildProjectAndResultList(
              context,
              matchedProjects: matchedProjects,
              results: const <SearchResultItem>[],
              scheme: scheme,
              textTheme: textTheme,
            )
          : NotEmptyState(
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
        if (matchedProjects.isEmpty && results.isEmpty) {
          return const NotEmptyState(
            icon: LucideIcons.searchX,
            mediaVariant: NotEmptyMediaVariant.icon,
            title: AppStrings.noSearchResultsTitle,
            description: AppStrings.noSearchResultsBody,
          );
        }
        return _buildProjectAndResultList(
          context,
          matchedProjects: matchedProjects,
          results: results,
          scheme: scheme,
          textTheme: textTheme,
        );
      },
    );
  }

  Widget _buildProjectAndResultList(
    BuildContext context, {
    required List<Project> matchedProjects,
    required List<SearchResultItem> results,
    required ColorScheme scheme,
    required TextTheme textTheme,
  }) {
    final totalCount = matchedProjects.length + results.length;
    return ListView.separated(
      padding: EdgeInsets.fromLTRB(
        NotSpacing.lg,
        NotSpacing.xs,
        NotSpacing.lg,
        AppShell.bottomClearance + MediaQuery.paddingOf(context).bottom,
      ),
      itemCount: totalCount,
      separatorBuilder: (_, _) => const SizedBox(height: NotSpacing.sm),
      itemBuilder: (context, index) {
        if (index < matchedProjects.length) {
          final project = matchedProjects[index];
          return NotCard(
            size: NotCardSize.sm,
            onTap: () {
              GoRouter.maybeOf(context)
                  ?.push(AppRoutes.projectBoard(project.id));
            },
            child: Row(
              children: [
                Icon(
                  project.isInbox
                      ? LucideIcons.inbox
                      : LucideIcons.folderKanban,
                  size: NotIconSize.md,
                  color: scheme.primary,
                ),
                const SizedBox(width: NotSpacing.sm),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      NotBadge(
                        label: AppStrings.projectLabel,
                        variant: NotBadgeVariant.primarySoft,
                      ),
                      const SizedBox(height: NotSpacing.xs),
                      Text(project.name, style: textTheme.titleSmall),
                    ],
                  ),
                ),
                const SizedBox(width: NotSpacing.xs),
                Icon(
                  LucideIcons.chevronRight,
                  size: NotIconSize.sm,
                  color: scheme.onSurfaceVariant,
                ),
              ],
            ),
          );
        }
        final item = results[index - matchedProjects.length];
        final isTask = item.entityType == SearchEntityType.task;
        final preview = isTask
            ? item.preview.trim()
            : stripMarkdownPreview(item.preview);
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
          child: Row(
            children: [
              Expanded(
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
                    if (preview.isNotEmpty) ...[
                      const SizedBox(height: NotSpacing.xxs),
                      Text(
                        preview,
                        maxLines: 2,
                        overflow: TextOverflow.ellipsis,
                        style: textTheme.bodySmall?.copyWith(
                          color: scheme.onSurfaceVariant,
                        ),
                      ),
                    ],
                  ],
                ),
              ),
              const SizedBox(width: NotSpacing.xs),
              Icon(
                LucideIcons.chevronRight,
                size: NotIconSize.sm,
                color: scheme.onSurfaceVariant,
              ),
            ],
          ),
        );
      },
    );
  }
}

class _HeroStatTile extends StatelessWidget {
  const _HeroStatTile({
    required this.label,
    required this.count,
    required this.icon,
    required this.backgroundColor,
    required this.foregroundColor,
    required this.onTap,
  });

  final String label;
  final int count;
  final IconData icon;
  final Color backgroundColor;
  final Color foregroundColor;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final textTheme = context.textTheme;
    return NotCard(
      color: backgroundColor,
      borderColor: Colors.transparent,
      showShadow: false,
      padding: const EdgeInsets.all(NotSpacing.lg),
      onTap: onTap,
      semanticLabel: '$count $label',
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        mainAxisAlignment: MainAxisAlignment.spaceBetween,
        children: [
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Container(
                padding: const EdgeInsets.all(NotSpacing.xs),
                decoration: BoxDecoration(
                  color: foregroundColor.withValues(alpha: 0.08),
                  borderRadius: BorderRadius.circular(NotRadius.lg),
                ),
                child: Icon(icon, size: NotIconSize.md, color: foregroundColor),
              ),
              Icon(
                LucideIcons.chevronRight,
                size: NotIconSize.sm,
                color: foregroundColor.withValues(alpha: 0.72),
              ),
            ],
          ),
          const SizedBox(height: NotSpacing.xl),
          Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                '$count',
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: textTheme.displaySmall?.copyWith(
                  color: foregroundColor,
                  fontWeight: FontWeight.w700,
                ),
              ),
              Text(
                label,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: textTheme.labelLarge?.copyWith(color: foregroundColor),
              ),
            ],
          ),
        ],
      ),
    );
  }
}

class _CompactStatTile extends StatelessWidget {
  const _CompactStatTile({
    required this.label,
    required this.count,
    required this.icon,
    required this.backgroundColor,
    required this.foregroundColor,
    required this.onTap,
  });

  final String label;
  final int count;
  final IconData icon;
  final Color backgroundColor;
  final Color foregroundColor;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final textTheme = context.textTheme;
    return NotCard(
      color: backgroundColor,
      borderColor: Colors.transparent,
      showShadow: false,
      padding: const EdgeInsets.symmetric(
        horizontal: NotSpacing.lg,
        vertical: NotSpacing.md,
      ),
      onTap: onTap,
      semanticLabel: '$count $label',
      child: Row(
        children: [
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                Text(
                  '$count',
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: textTheme.headlineSmall?.copyWith(
                    color: foregroundColor,
                    fontWeight: FontWeight.w700,
                  ),
                ),
                Text(
                  label,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: textTheme.labelMedium?.copyWith(
                    color: foregroundColor,
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(width: NotSpacing.sm),
          Icon(
            icon,
            size: NotIconSize.lg,
            color: foregroundColor.withValues(alpha: 0.8),
          ),
        ],
      ),
    );
  }
}

class _ActiveTaskPreviewCard extends StatelessWidget {
  const _ActiveTaskPreviewCard({required this.activeTask, required this.onTap});

  final ActiveTask activeTask;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final scheme = context.colorScheme;
    final textTheme = context.textTheme;
    final description = activeTask.task.description.trim();
    final tint = resolveCardColors(context, activeTask.task.color);
    final isTinted = tint.background != null;
    final titleColor = tint.foreground ?? scheme.onSurface;
    final mutedColor = tint.mutedForeground ?? scheme.onSurfaceVariant;

    return NotCard(
      size: NotCardSize.sm,
      color: tint.background,
      showShadow: !isTinted,
      borderColor: isTinted ? Colors.transparent : null,
      onTap: onTap,
      child: Row(
        children: [
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  activeTask.task.title,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: textTheme.titleSmall?.copyWith(color: titleColor),
                ),
                if (description.isNotEmpty) ...[
                  const SizedBox(height: NotSpacing.xxs),
                  Text(
                    description,
                    maxLines: 2,
                    overflow: TextOverflow.ellipsis,
                    style: textTheme.bodySmall?.copyWith(color: mutedColor),
                  ),
                ],
                const SizedBox(height: NotSpacing.sm),
                Wrap(
                  spacing: NotSpacing.xs,
                  runSpacing: NotSpacing.xs,
                  children: [
                    const NotBadge(
                      label: AppStrings.statusDoing,
                      icon: LucideIcons.clock,
                      variant: NotBadgeVariant.doing,
                    ),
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
          const SizedBox(width: NotSpacing.sm),
          Icon(
            LucideIcons.chevronRight,
            size: NotIconSize.sm,
            color: mutedColor,
          ),
        ],
      ),
    );
  }
}

class _GroupedNoteRow extends StatelessWidget {
  const _GroupedNoteRow({required this.note, required this.onTap});

  final NoteSummary note;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final scheme = context.colorScheme;
    final textTheme = context.textTheme;
    final preview = stripMarkdownPreview(note.bodyPreview);
    final isPinned = note.pinnedAt != null;

    return InkWell(
      onTap: onTap,
      child: ConstrainedBox(
        constraints: const BoxConstraints(minHeight: NotSizes.minTouchTarget),
        child: Padding(
          padding: const EdgeInsets.symmetric(
            horizontal: NotSpacing.lg,
            vertical: NotSpacing.md,
          ),
          child: Row(
            children: [
              Icon(
                isPinned ? LucideIcons.pin : LucideIcons.fileText,
                size: NotIconSize.sm,
                color: isPinned ? scheme.primary : scheme.onSurfaceVariant,
              ),
              const SizedBox(width: NotSpacing.md),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      note.title,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: textTheme.titleSmall,
                    ),
                    if (preview.isNotEmpty) ...[
                      const SizedBox(height: NotSpacing.xxs),
                      Text(
                        preview,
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
              const SizedBox(width: NotSpacing.sm),
              Text(
                DateFormat.MMMd().format(note.updatedAt.toLocal()),
                style: textTheme.labelSmall?.copyWith(
                  color: scheme.onSurfaceVariant,
                ),
              ),
              const SizedBox(width: NotSpacing.xs),
              Icon(
                LucideIcons.chevronRight,
                size: NotIconSize.xs,
                color: scheme.onSurfaceVariant,
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _GroupedActivityRow extends StatelessWidget {
  const _GroupedActivityRow({
    required this.entry,
    required this.foregroundColor,
    required this.onTap,
  });

  final AgentActivityItem entry;
  final Color foregroundColor;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final textTheme = context.textTheme;
    return InkWell(
      onTap: onTap,
      child: ConstrainedBox(
        constraints: const BoxConstraints(minHeight: NotSizes.minTouchTarget),
        child: Padding(
          padding: const EdgeInsets.symmetric(
            horizontal: NotSpacing.lg,
            vertical: NotSpacing.md,
          ),
          child: Row(
            children: [
              Icon(
                LucideIcons.bot,
                size: NotIconSize.sm,
                color: foregroundColor,
              ),
              const SizedBox(width: NotSpacing.md),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      _formatActivityAction(entry.action),
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: textTheme.titleSmall?.copyWith(
                        color: foregroundColor,
                      ),
                    ),
                    Text(
                      DateFormat.MMMd().add_Hm().format(
                        entry.createdAt.toLocal(),
                      ),
                      style: textTheme.bodySmall?.copyWith(
                        color: foregroundColor.withValues(alpha: 0.8),
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(width: NotSpacing.sm),
              Icon(
                LucideIcons.chevronRight,
                size: NotIconSize.xs,
                color: foregroundColor.withValues(alpha: 0.72),
              ),
            ],
          ),
        ),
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
    final scheme = context.colorScheme;
    final textTheme = context.textTheme;
    return Row(
      children: [
        Expanded(child: Text(title, style: textTheme.titleMedium)),
        if (actionLabel != null && onAction != null)
          Semantics(
            button: true,
            label: actionLabel,
            excludeSemantics: true,
            child: InkWell(
              onTap: onAction,
              borderRadius: BorderRadius.circular(NotRadius.full),
              child: ConstrainedBox(
                constraints: const BoxConstraints(
                  minHeight: NotSizes.minTouchTarget,
                ),
                child: Padding(
                  padding: const EdgeInsets.symmetric(
                    horizontal: NotSpacing.xs,
                  ),
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Text(
                        actionLabel!,
                        style: textTheme.labelLarge?.copyWith(
                          color: scheme.primary,
                        ),
                      ),
                      const SizedBox(width: NotSpacing.xxs),
                      Icon(
                        LucideIcons.chevronRight,
                        size: NotIconSize.xs,
                        color: scheme.primary,
                      ),
                    ],
                  ),
                ),
              ),
            ),
          ),
      ],
    );
  }
}
