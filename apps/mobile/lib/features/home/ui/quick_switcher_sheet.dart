import 'dart:async';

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
import '../../tasks/data/task_model.dart';
import '../../tasks/providers/tasks_providers.dart';
import '../../tasks/ui/task_detail_sheet.dart';
import '../data/recent_items_store.dart';

final recentItemsStoreProvider = Provider<RecentItemsStore>(
  (ref) => RecentItemsStore(),
);

final recentItemsProvider = FutureProvider<List<RecentItem>>((ref) {
  return ref.read(recentItemsStoreProvider).load();
});

Future<void> showQuickSwitcherSheet(BuildContext context) {
  final router = GoRouter.maybeOf(context);
  return showNotBottomSheet<void>(
    context: context,
    title: AppStrings.quickSwitcherTitle,
    builder: (sheetContext) {
      return _QuickSwitcherBody(router: router);
    },
  );
}

class _QuickSwitcherBody extends ConsumerStatefulWidget {
  const _QuickSwitcherBody({this.router});

  final GoRouter? router;

  @override
  ConsumerState<_QuickSwitcherBody> createState() => _QuickSwitcherBodyState();
}

class _QuickSwitcherBodyState extends ConsumerState<_QuickSwitcherBody> {
  final TextEditingController _queryController = TextEditingController();
  String _query = '';

  @override
  void dispose() {
    _queryController.dispose();
    super.dispose();
  }

  void _openItem(BuildContext context, RecentItem item) {
    unawaited(ref.read(recentItemsStoreProvider).record(item));
    ref.invalidate(recentItemsProvider);
    Navigator.of(context).pop();
    switch (item.type) {
      case RecentEntityType.project:
        widget.router?.push(AppRoutes.projectBoard(item.id));
      case RecentEntityType.task:
        final projectId = item.projectId;
        if (projectId != null && projectId.isNotEmpty) {
          showTaskDetailSheet(context, projectId: projectId, taskId: item.id);
        }
      case RecentEntityType.note:
        widget.router?.push(AppRoutes.noteDetail(item.id));
    }
  }

  IconData _iconFor(RecentEntityType type) {
    return switch (type) {
      RecentEntityType.project => LucideIcons.folderKanban,
      RecentEntityType.task => LucideIcons.squareCheck,
      RecentEntityType.note => LucideIcons.notebookText,
    };
  }

  String _labelFor(RecentEntityType type) {
    return switch (type) {
      RecentEntityType.project => AppStrings.projectLabel,
      RecentEntityType.task => AppStrings.quickCaptureTypeTask,
      RecentEntityType.note => AppStrings.quickCaptureTypeNote,
    };
  }

  @override
  Widget build(BuildContext context) {
    final scheme = context.colorScheme;
    final textTheme = context.textTheme;
    final recentItems =
        ref.watch(recentItemsProvider).value ?? const <RecentItem>[];
    final projects =
        ref.watch(projectsStreamProvider(includeArchived: false)).value ??
        const <Project>[];
    final activeTasks =
        ref.watch(activeTasksProvider).value ?? const <ActiveTask>[];
    final notes =
        ref.watch(recentNotesProvider(includeArchivedProjects: false)).value ??
        const <NoteSummary>[];

    final normalizedQuery = _query.trim().toLowerCase();
    final List<RecentItem> displayedItems;
    if (normalizedQuery.isEmpty) {
      displayedItems = recentItems;
    } else {
      final now = DateTime.now().toUtc();
      final matches = <RecentItem>[
        for (final project in projects)
          if (project.name.toLowerCase().contains(normalizedQuery))
            RecentItem(
              type: RecentEntityType.project,
              id: project.id,
              title: project.name,
              openedAt: now,
            ),
        for (final activeTask in activeTasks)
          if (activeTask.task.title.toLowerCase().contains(normalizedQuery))
            RecentItem(
              type: RecentEntityType.task,
              id: activeTask.task.id,
              projectId: activeTask.task.projectId,
              title: activeTask.task.title,
              openedAt: now,
            ),
        for (final note in notes)
          if (note.title.toLowerCase().contains(normalizedQuery))
            RecentItem(
              type: RecentEntityType.note,
              id: note.id,
              projectId: note.projectId,
              title: note.title,
              openedAt: now,
            ),
      ];
      displayedItems = matches.take(15).toList();
    }

    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        NotSearchBar(
          controller: _queryController,
          hintText: AppStrings.quickSwitcherHint,
          onChanged: (value) => setState(() => _query = value),
        ),
        const SizedBox(height: NotSpacing.md),
        if (normalizedQuery.isEmpty && displayedItems.isNotEmpty) ...[
          Text(
            AppStrings.recentlyOpenedTitle,
            style: textTheme.labelLarge?.copyWith(
              color: scheme.onSurfaceVariant,
            ),
          ),
          const SizedBox(height: NotSpacing.xs),
        ],
        if (displayedItems.isEmpty)
          Padding(
            padding: const EdgeInsets.symmetric(vertical: NotSpacing.xl),
            child: Text(
              AppStrings.quickSwitcherEmpty,
              textAlign: TextAlign.center,
              style: textTheme.bodyMedium?.copyWith(
                color: scheme.onSurfaceVariant,
              ),
            ),
          )
        else
          ConstrainedBox(
            constraints: const BoxConstraints(maxHeight: 340),
            child: ListView.separated(
              shrinkWrap: true,
              itemCount: displayedItems.length,
              separatorBuilder: (_, _) => Divider(
                height: 1,
                thickness: 1,
                color: scheme.outlineVariant.withValues(alpha: 0.6),
              ),
              itemBuilder: (context, index) {
                final item = displayedItems[index];
                return ListTile(
                  minTileHeight: NotSizes.minTouchTarget,
                  contentPadding: const EdgeInsets.symmetric(
                    horizontal: NotSpacing.xs,
                  ),
                  leading: Icon(
                    _iconFor(item.type),
                    size: NotIconSize.md,
                    color: scheme.onSurfaceVariant,
                  ),
                  title: Text(
                    item.title,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: textTheme.titleSmall,
                  ),
                  trailing: NotBadge(
                    label: _labelFor(item.type),
                    variant: NotBadgeVariant.neutral,
                  ),
                  onTap: () => _openItem(context, item),
                );
              },
            ),
          ),
      ],
    );
  }
}
