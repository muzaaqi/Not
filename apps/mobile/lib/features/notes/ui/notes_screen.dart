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
import '../../projects/data/project_model.dart';
import '../../projects/providers/projects_providers.dart';
import '../data/note_model.dart';
import '../providers/notes_providers.dart';
import 'create_note_sheet.dart';
import 'note_actions_sheet.dart';
import 'note_card.dart';

enum _NoteFilter { all, pinned, diagrams, agent }

class NotesScreen extends ConsumerStatefulWidget {
  const NotesScreen({super.key});

  @override
  ConsumerState<NotesScreen> createState() => _NotesScreenState();
}

class _NotesScreenState extends ConsumerState<NotesScreen> {
  final TextEditingController _searchController = TextEditingController();
  _NoteFilter _filter = _NoteFilter.all;
  String _query = '';

  @override
  void dispose() {
    _searchController.dispose();
    super.dispose();
  }

  List<NoteSummary> _applyFilters(
    List<NoteSummary> notes,
    Map<String, String> projectNames,
  ) {
    final normalizedQuery = _query.trim().toLowerCase();
    return notes.where((note) {
      final matchesFilter = switch (_filter) {
        _NoteFilter.all => true,
        _NoteFilter.pinned => note.pinnedAt != null,
        _NoteFilter.diagrams =>
          note.hasDiagram || note.bodyPreview.contains('```mermaid'),
        _NoteFilter.agent => note.createdBy == 'agent',
      };
      if (!matchesFilter) {
        return false;
      }
      if (normalizedQuery.isEmpty) {
        return true;
      }
      final projectName = projectNames[note.projectId]?.toLowerCase() ?? '';
      return note.title.toLowerCase().contains(normalizedQuery) ||
          note.bodyPreview.toLowerCase().contains(normalizedQuery) ||
          projectName.contains(normalizedQuery);
    }).toList();
  }

  void _clearFilters() {
    _searchController.clear();
    setState(() {
      _query = '';
      _filter = _NoteFilter.all;
    });
  }

  @override
  Widget build(BuildContext context) {
    final notesAsync = ref.watch(
      recentNotesProvider(includeArchivedProjects: false),
    );
    final linkCounts =
        ref.watch(allNoteLinkCountsProvider).value ?? const <String, int>{};
    final projects =
        ref.watch(projectsStreamProvider(includeArchived: true)).value ??
        const <Project>[];
    final projectNames = <String, String>{
      for (final project in projects) project.id: project.name,
    };
    final totalCount = notesAsync.hasError
        ? 0
        : (notesAsync.value?.length ?? 0);
    final swipeConfig = ref.watch(noteSwipeActionsProvider);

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
                    AppStrings.navNotes,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: context.textTheme.headlineMedium,
                  ),
                ),
                if (totalCount > 0) ...[
                  const SizedBox(width: NotSpacing.sm),
                  NotBadge(
                    icon: LucideIcons.notebookText,
                    label: '$totalCount',
                    variant: NotBadgeVariant.neutral,
                  ),
                ],
              ],
            ),
          ),
        ),
        Expanded(
          child: notesAsync.when(
            loading: () => const Center(child: CircularProgressIndicator()),
            error: (_, _) => NotEmptyState(
              icon: LucideIcons.circleAlert,
              mediaVariant: NotEmptyMediaVariant.icon,
              title: AppStrings.errorUnknown,
              description: AppStrings.errorLoadNotes,
              actionLabel: AppStrings.retry,
              onAction: () {
                ref.invalidate(
                  recentNotesProvider(includeArchivedProjects: false),
                );
              },
            ),
            data: (allNotes) {
              if (allNotes.isEmpty) {
                return RefreshIndicator(
                  onRefresh: () => ref.read(syncEngineProvider).syncNow(),
                  child: CustomScrollView(
                    physics: const AlwaysScrollableScrollPhysics(),
                    slivers: [
                      SliverFillRemaining(
                        hasScrollBody: false,
                        child: NotEmptyState(
                          icon: LucideIcons.notebookPen,
                          mediaVariant: NotEmptyMediaVariant.icon,
                          title: AppStrings.emptyNotesTitle,
                          description: AppStrings.emptyNotesBody,
                          actionLabel: AppStrings.createNote,
                          onAction: () => showCreateNoteSheet(context),
                        ),
                      ),
                    ],
                  ),
                );
              }

              final filtered = _applyFilters(allNotes, projectNames);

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
                        NotFilterBar<_NoteFilter>(
                          variant: NotFilterVariant.outline,
                          selected: _filter,
                          onSelected: (value) {
                            setState(() => _filter = value);
                          },
                          options: const [
                            NotFilterOption<_NoteFilter>(
                              value: _NoteFilter.all,
                              label: AppStrings.filterAll,
                              icon: LucideIcons.layers,
                            ),
                            NotFilterOption<_NoteFilter>(
                              value: _NoteFilter.pinned,
                              label: AppStrings.filterPinned,
                              icon: LucideIcons.pin,
                            ),
                            NotFilterOption<_NoteFilter>(
                              value: _NoteFilter.diagrams,
                              label: AppStrings.filterWithDiagrams,
                              icon: LucideIcons.workflow,
                            ),
                            NotFilterOption<_NoteFilter>(
                              value: _NoteFilter.agent,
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
                          if (filtered.isEmpty)
                            SliverFillRemaining(
                              hasScrollBody: false,
                              child: NotEmptyState(
                                icon: LucideIcons.searchX,
                                mediaVariant: NotEmptyMediaVariant.icon,
                                title: AppStrings.noMatchingNotesTitle,
                                description: AppStrings.noMatchingNotesBody,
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
                                  final note = filtered[index];
                                  void runNoteSwipe(NoteSwipeAction action) {
                                    switch (action) {
                                      case NoteSwipeAction.pin:
                                        ref
                                            .read(
                                              notesControllerProvider.notifier,
                                            )
                                            .updateNote(
                                              noteId: note.id,
                                              pinned: note.pinnedAt == null,
                                            );
                                      case NoteSwipeAction.move:
                                        showNoteActionsSheet(
                                          context,
                                          note: note,
                                        );
                                      case NoteSwipeAction.delete:
                                        confirmAndDeleteNote(
                                          context,
                                          note: note,
                                        );
                                      case NoteSwipeAction.none:
                                        return;
                                    }
                                  }

                                  return NoteCard(
                                    note: note,
                                    projectName: projectNames[note.projectId],
                                    linkedTasksCount: linkCounts[note.id] ?? 0,
                                    swipeRightAction: swipeConfig.swipeRight,
                                    swipeLeftAction: swipeConfig.swipeLeft,
                                    onSwipeRight: () =>
                                        runNoteSwipe(swipeConfig.swipeRight),
                                    onSwipeLeft: () =>
                                        runNoteSwipe(swipeConfig.swipeLeft),
                                    onTap: () => GoRouter.maybeOf(context)
                                        ?.push(AppRoutes.noteDetail(note.id)),
                                    onLongPress: () => showNoteActionsSheet(
                                      context,
                                      note: note,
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
          ),
        ),
      ],
    );
  }
}
