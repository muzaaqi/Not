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
import '../../auth/providers/auth_controller.dart';
import '../data/project_model.dart';
import '../data/project_task_counts.dart';
import '../providers/projects_providers.dart';
import 'project_actions_sheet.dart';
import 'project_form_sheet.dart';

enum _ProjectFilter { all, pinned, archived }

class ProjectsScreen extends ConsumerStatefulWidget {
  const ProjectsScreen({super.key});

  @override
  ConsumerState<ProjectsScreen> createState() => _ProjectsScreenState();
}

class _ProjectsScreenState extends ConsumerState<ProjectsScreen> {
  final TextEditingController _searchController = TextEditingController();
  _ProjectFilter _filter = _ProjectFilter.all;
  String _query = '';

  @override
  void dispose() {
    _searchController.dispose();
    super.dispose();
  }

  List<Project> _applyFilters(List<Project> projects) {
    final normalizedQuery = _query.trim().toLowerCase();
    return projects.where((project) {
      final matchesFilter = switch (_filter) {
        _ProjectFilter.all => project.archivedAt == null,
        _ProjectFilter.pinned =>
          project.archivedAt == null && project.pinnedAt != null,
        _ProjectFilter.archived => project.archivedAt != null,
      };
      if (!matchesFilter) {
        return false;
      }
      if (normalizedQuery.isEmpty) {
        return true;
      }
      return project.name.toLowerCase().contains(normalizedQuery);
    }).toList();
  }

  void _clearFilters() {
    _searchController.clear();
    setState(() {
      _query = '';
      _filter = _ProjectFilter.all;
    });
  }

  Future<void> _confirmSignOut() async {
    final confirmed = await showDialog<bool>(
      context: context,
      useRootNavigator: true,
      builder: (dialogContext) {
        return AlertDialog(
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(NotRadius.xl4),
          ),
          title: const Text(AppStrings.signOutConfirmTitle),
          content: const Text(AppStrings.signOutConfirmBody),
          actions: [
            NotButton(
              label: AppStrings.cancel,
              variant: NotButtonVariant.outline,
              onPressed: () => Navigator.of(dialogContext).pop(false),
            ),
            NotButton(
              label: AppStrings.signOut,
              variant: NotButtonVariant.destructive,
              onPressed: () => Navigator.of(dialogContext).pop(true),
            ),
          ],
        );
      },
    );
    if (confirmed != true || !mounted) {
      return;
    }
    await ref.read(authControllerProvider.notifier).signOut();
  }

  @override
  Widget build(BuildContext context) {
    final projectsAsync = ref.watch(
      projectsStreamProvider(includeArchived: true),
    );
    final countsMap =
        ref.watch(projectTaskCountsProvider).value ??
        const <String, ProjectTaskCounts>{};
    final swipeConfig = ref.watch(projectSwipeActionsProvider);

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
                    AppStrings.navProjects,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: context.textTheme.headlineMedium,
                  ),
                ),
                NotButton(
                  variant: NotButtonVariant.icon,
                  icon: LucideIcons.logOut,
                  semanticLabel: AppStrings.signOut,
                  onPressed: _confirmSignOut,
                ),
              ],
            ),
          ),
        ),
        Expanded(
          child: projectsAsync.when(
            loading: () => const Center(child: CircularProgressIndicator()),
            error: (_, _) => NotEmptyState(
              icon: LucideIcons.circleAlert,
              mediaVariant: NotEmptyMediaVariant.icon,
              title: AppStrings.errorUnknown,
              description: AppStrings.errorLoadProjects,
              actionLabel: AppStrings.retry,
              onAction: () {
                ref.invalidate(projectsStreamProvider(includeArchived: true));
              },
            ),
            data: (allProjects) {
              if (allProjects.isEmpty) {
                return NotEmptyState(
                  icon: LucideIcons.folderPlus,
                  mediaVariant: NotEmptyMediaVariant.icon,
                  title: AppStrings.emptyProjectsTitle,
                  description: AppStrings.emptyProjectsBody,
                  actionLabel: AppStrings.createProject,
                  onAction: () => showCreateProjectSheet(context),
                );
              }

              final filtered = _applyFilters(allProjects);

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
                        NotFilterBar<_ProjectFilter>(
                          variant: NotFilterVariant.outline,
                          selected: _filter,
                          onSelected: (value) {
                            setState(() => _filter = value);
                          },
                          options: const [
                            NotFilterOption<_ProjectFilter>(
                              value: _ProjectFilter.all,
                              label: AppStrings.filterAll,
                              icon: LucideIcons.layers,
                            ),
                            NotFilterOption<_ProjectFilter>(
                              value: _ProjectFilter.pinned,
                              label: AppStrings.filterPinned,
                              icon: LucideIcons.pin,
                            ),
                            NotFilterOption<_ProjectFilter>(
                              value: _ProjectFilter.archived,
                              label: AppStrings.filterArchived,
                              icon: LucideIcons.archive,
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
                          if (filtered.isEmpty)
                            SliverFillRemaining(
                              hasScrollBody: false,
                              child:
                                  (_filter == _ProjectFilter.all &&
                                      _query.trim().isEmpty)
                                  ? NotEmptyState(
                                      icon: LucideIcons.archive,
                                      mediaVariant: NotEmptyMediaVariant.icon,
                                      title: AppStrings.emptyProjectsTitle,
                                      description:
                                          AppStrings.onlyArchivedProjectsBody,
                                      actionLabel: AppStrings.viewArchived,
                                      onAction: () {
                                        setState(
                                          () =>
                                              _filter = _ProjectFilter.archived,
                                        );
                                      },
                                    )
                                  : NotEmptyState(
                                      icon: LucideIcons.searchX,
                                      mediaVariant: NotEmptyMediaVariant.icon,
                                      title: AppStrings.noMatchingProjectsTitle,
                                      description:
                                          AppStrings.noMatchingProjectsBody,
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
                                itemCount: filtered.length,
                                separatorBuilder: (_, _) =>
                                    const SizedBox(height: NotSpacing.md),
                                itemBuilder: (context, index) {
                                  final project = filtered[index];
                                  final counts =
                                      countsMap[project.id] ??
                                      const ProjectTaskCounts();
                                  return _ProjectCard(
                                    project: project,
                                    counts: counts,
                                    swipeConfig: swipeConfig,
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

class _ProjectCard extends ConsumerWidget {
  const _ProjectCard({
    required this.project,
    required this.counts,
    required this.swipeConfig,
  });

  final Project project;
  final ProjectTaskCounts counts;
  final ProjectSwipeConfig swipeConfig;

  bool _isAllowed(ProjectSwipeAction action) {
    if (action == ProjectSwipeAction.none) {
      return false;
    }
    if (project.isInbox &&
        (action == ProjectSwipeAction.archive ||
            action == ProjectSwipeAction.delete)) {
      return false;
    }
    if (project.archivedAt != null && action == ProjectSwipeAction.pin) {
      return false;
    }
    return true;
  }

  Future<void> _handleAction(
    BuildContext context,
    WidgetRef ref,
    ProjectSwipeAction action,
  ) async {
    final messenger = ScaffoldMessenger.maybeOf(context);
    final controller = ref.read(projectsControllerProvider.notifier);
    switch (action) {
      case ProjectSwipeAction.pin:
        await controller.updateProject(
          projectId: project.id,
          pinned: project.pinnedAt == null,
        );
      case ProjectSwipeAction.archive:
        final nextArchived = project.archivedAt == null;
        await controller.updateProject(
          projectId: project.id,
          archived: nextArchived,
        );
        if (messenger != null && messenger.mounted) {
          messenger
            ..hideCurrentSnackBar()
            ..showSnackBar(
              SnackBar(
                behavior: SnackBarBehavior.floating,
                duration: NotDuration.toast,
                content: Text(
                  nextArchived
                      ? AppStrings.projectArchived
                      : AppStrings.projectUnarchived,
                ),
                action: SnackBarAction(
                  label: AppStrings.undo,
                  onPressed: () {
                    controller.updateProject(
                      projectId: project.id,
                      archived: !nextArchived,
                    );
                  },
                ),
              ),
            );
        }
      case ProjectSwipeAction.delete:
        final confirmed = await showDialog<bool>(
          context: context,
          useRootNavigator: true,
          builder: (dialogContext) {
            return AlertDialog(
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(NotRadius.xl4),
              ),
              title: const Text(AppStrings.deleteProjectConfirmTitle),
              content: const Text(AppStrings.deleteProjectConfirmBody),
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
        await controller.deleteProject(project.id);
        if (messenger != null && messenger.mounted) {
          messenger
            ..hideCurrentSnackBar()
            ..showSnackBar(
              const SnackBar(content: Text(AppStrings.projectDeleted)),
            );
        }
      case ProjectSwipeAction.none:
        return;
    }
  }

  Widget _buildSwipeBackground(
    BuildContext context, {
    required ProjectSwipeAction action,
    required bool isStartToEnd,
  }) {
    final scheme = context.colorScheme;
    final notColors = context.notColors;
    final (background, foreground, icon, label) = switch (action) {
      ProjectSwipeAction.pin => (
        notColors.primarySoft,
        notColors.primarySoftForeground,
        project.pinnedAt != null ? LucideIcons.pinOff : LucideIcons.pin,
        project.pinnedAt != null ? AppStrings.unpin : AppStrings.pin,
      ),
      ProjectSwipeAction.archive => (
        notColors.warningSoft,
        notColors.warningSoftForeground,
        project.archivedAt != null
            ? LucideIcons.archiveRestore
            : LucideIcons.archive,
        project.archivedAt != null ? AppStrings.unarchive : AppStrings.archive,
      ),
      ProjectSwipeAction.delete => (
        scheme.errorContainer,
        scheme.onErrorContainer,
        LucideIcons.trash2,
        AppStrings.delete,
      ),
      ProjectSwipeAction.none => (
        Colors.transparent,
        Colors.transparent,
        LucideIcons.circle,
        '',
      ),
    };

    return Container(
      decoration: BoxDecoration(
        color: background,
        borderRadius: BorderRadius.circular(NotRadius.xl4),
      ),
      padding: const EdgeInsets.symmetric(horizontal: NotSpacing.lg),
      alignment: isStartToEnd ? Alignment.centerLeft : Alignment.centerRight,
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          if (!isStartToEnd) ...[
            Text(
              label,
              style: context.textTheme.labelLarge?.copyWith(color: foreground),
            ),
            const SizedBox(width: NotSpacing.xs),
          ],
          Icon(icon, size: NotIconSize.md, color: foreground),
          if (isStartToEnd) ...[
            const SizedBox(width: NotSpacing.xs),
            Text(
              label,
              style: context.textTheme.labelLarge?.copyWith(color: foreground),
            ),
          ],
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final scheme = context.colorScheme;
    final textTheme = context.textTheme;
    final hasCustomIcon = project.icon != null && project.icon!.isNotEmpty;

    final card = NotCard(
      size: NotCardSize.sm,
      onTap: () {
        GoRouter.maybeOf(context)?.go(AppRoutes.projectBoard(project.id));
      },
      onLongPress: () => showProjectActionsSheet(context, project: project),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              ConstrainedBox(
                constraints: const BoxConstraints(minWidth: 36, minHeight: 36),
                child: DecoratedBox(
                  decoration: BoxDecoration(
                    color: scheme.surfaceContainerHighest,
                    borderRadius: BorderRadius.circular(NotRadius.lg),
                  ),
                  child: Padding(
                    padding: const EdgeInsets.all(NotSpacing.xs),
                    child: Center(
                      child: hasCustomIcon
                          ? Text(project.icon!, style: textTheme.titleMedium)
                          : Icon(
                              project.isInbox
                                  ? LucideIcons.inbox
                                  : LucideIcons.folderKanban,
                              size: NotIconSize.md,
                              color: project.isInbox
                                  ? scheme.primary
                                  : scheme.onSurfaceVariant,
                            ),
                    ),
                  ),
                ),
              ),
              const SizedBox(width: NotSpacing.md),
              Expanded(
                child: Text(
                  project.name,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: textTheme.titleMedium,
                ),
              ),
              if (project.pinnedAt != null) ...[
                const SizedBox(width: NotSpacing.xs),
                Semantics(
                  label: AppStrings.pinnedLabel,
                  child: Icon(
                    LucideIcons.pin,
                    size: NotIconSize.sm,
                    color: scheme.primary,
                  ),
                ),
              ],
              NotButton(
                variant: NotButtonVariant.icon,
                icon: LucideIcons.ellipsisVertical,
                semanticLabel: AppStrings.projectActionsLabel,
                onPressed: () =>
                    showProjectActionsSheet(context, project: project),
              ),
            ],
          ),
          const SizedBox(height: NotSpacing.md),
          Wrap(
            spacing: NotSpacing.xs,
            runSpacing: NotSpacing.xs,
            children: [
              NotBadge(
                label: '${counts.todo} ${AppStrings.statusTodo}',
                icon: LucideIcons.circle,
                variant: NotBadgeVariant.todo,
              ),
              NotBadge(
                label: '${counts.doing} ${AppStrings.statusDoing}',
                icon: LucideIcons.clock,
                variant: NotBadgeVariant.doing,
              ),
              NotBadge(
                label: '${counts.done} ${AppStrings.statusDone}',
                icon: LucideIcons.circleCheck,
                variant: NotBadgeVariant.done,
              ),
              if (project.createdBy == 'agent')
                NotBadge(
                  label:
                      project.createdByLabel ??
                      AppStrings.welcomePreviewMcpLabel,
                  icon: LucideIcons.bot,
                  variant: NotBadgeVariant.agent,
                ),
              if (project.archivedAt != null)
                const NotBadge(
                  label: AppStrings.archivedLabel,
                  icon: LucideIcons.archive,
                  variant: NotBadgeVariant.outline,
                ),
            ],
          ),
          if (counts.total > 0) ...[
            const SizedBox(height: NotSpacing.md),
            NotProgressBar(
              value: counts.progress,
              semanticLabel: AppStrings.statusDone,
            ),
          ],
        ],
      ),
    );

    final canSwipeRight = _isAllowed(swipeConfig.swipeRight);
    final canSwipeLeft = _isAllowed(swipeConfig.swipeLeft);
    if (!canSwipeRight && !canSwipeLeft) {
      return card;
    }

    final direction = canSwipeRight && canSwipeLeft
        ? DismissDirection.horizontal
        : (canSwipeRight
              ? DismissDirection.startToEnd
              : DismissDirection.endToStart);

    return Dismissible(
      key: ValueKey('project_swipe_${project.id}'),
      direction: direction,
      confirmDismiss: (dismissDirection) async {
        HapticFeedback.lightImpact();
        if (dismissDirection == DismissDirection.startToEnd && canSwipeRight) {
          await _handleAction(context, ref, swipeConfig.swipeRight);
        } else if (dismissDirection == DismissDirection.endToStart &&
            canSwipeLeft) {
          await _handleAction(context, ref, swipeConfig.swipeLeft);
        }
        return false;
      },
      background: canSwipeRight
          ? _buildSwipeBackground(
              context,
              action: swipeConfig.swipeRight,
              isStartToEnd: true,
            )
          : const SizedBox.shrink(),
      secondaryBackground: canSwipeLeft
          ? _buildSwipeBackground(
              context,
              action: swipeConfig.swipeLeft,
              isStartToEnd: false,
            )
          : const SizedBox.shrink(),
      child: card,
    );
  }
}
