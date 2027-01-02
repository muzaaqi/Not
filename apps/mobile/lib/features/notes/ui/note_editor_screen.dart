import 'dart:async';

import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:image_picker/image_picker.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:material_ui/material_ui.dart';

import '../../../core/router/app_routes.dart';
import '../../../core/settings/code_ligatures_provider.dart';
import '../../../core/settings/code_theme_preset_provider.dart';
import '../../../core/strings/app_strings.dart';
import '../../../core/sync/sync_providers.dart';
import '../../../core/theme/theme.dart';
import '../../../core/widgets/widgets.dart';
import '../../home/data/recent_items_store.dart';
import '../../projects/data/project_model.dart';
import '../../projects/providers/projects_providers.dart';
import '../../tasks/data/task_model.dart';
import '../../tasks/providers/tasks_providers.dart';
import '../../tasks/ui/task_detail_sheet.dart';
import '../data/markdown_checklist_helper.dart';
import '../data/markdown_outline_parser.dart';
import '../data/note_attachments_repository.dart';
import '../data/note_model.dart';
import '../providers/notes_providers.dart';
import 'live_markdown_editing_controller.dart';
import 'markdown_text_formatter.dart';
import 'markdown_toolbar.dart';
import 'not_markdown_view.dart';
import 'note_actions_sheet.dart';
import 'note_mode_pill.dart';
import 'note_outline_sheet.dart';
import 'note_revisions_sheet.dart';
import 'wiki_link_autocomplete.dart';

enum NoteEditorMode { read, edit, source }

class NoteEditorScreen extends ConsumerStatefulWidget {
  const NoteEditorScreen({
    super.key,
    required this.noteId,
    this.initialMode = NoteEditorMode.read,
    this.exportMarkdownFile,
  });

  final String noteId;
  final NoteEditorMode initialMode;
  final Future<String> Function(String filename, String content)?
  exportMarkdownFile;

  @override
  ConsumerState<NoteEditorScreen> createState() => _NoteEditorScreenState();
}

class _NoteEditorScreenState extends ConsumerState<NoteEditorScreen> {
  final TextEditingController _titleController = TextEditingController();
  final LiveMarkdownEditingController _bodyController =
      LiveMarkdownEditingController();
  final ScrollController _readScrollController = ScrollController();
  WikiLinkTrigger? _wikiLinkTrigger;
  late String _activeNoteId = widget.noteId;
  late NoteEditorMode _mode = widget.initialMode;
  StreamSubscription<({String entityType, String oldId, String newId})>?
  _remapSubscription;
  Timer? _saveTimer;
  NotesController? _notesController;
  bool _initializedFromNote = false;
  bool _isDirty = false;
  bool _isSaving = false;
  bool _saveFailed = false;
  bool _isDeleted = false;
  bool _lastSeenBodyLoaded = false;
  int _lastSeenVersion = 0;
  DateTime? _lastSeenUpdatedAt;
  String _lastSavedTitle = '';
  String _lastSavedBody = '';

  @override
  void initState() {
    super.initState();
    _notesController = ref.read(notesControllerProvider.notifier);
    try {
      _remapSubscription = ref.read(syncEngineProvider).entityRemaps.listen((
        event,
      ) {
        if (!mounted) {
          return;
        }
        if (event.entityType == 'notes' && event.oldId == _activeNoteId) {
          setState(() => _activeNoteId = event.newId);
        }
      });
    } on Object {
      _remapSubscription = null;
    }
    unawaited(
      _notesController!.fetchNoteDetail(_activeNoteId).catchError((Object _) {
        return null;
      }),
    );
  }

  @override
  void dispose() {
    _remapSubscription?.cancel();
    _saveTimer?.cancel();
    _flushPendingSave();
    _readScrollController.dispose();
    _titleController.dispose();
    _bodyController.dispose();
    super.dispose();
  }

  Future<void> _pickAndInsertImage(String noteId) async {
    final messenger = ScaffoldMessenger.maybeOf(context);
    final picker = ImagePicker();
    final picked = await picker.pickImage(
      source: ImageSource.gallery,
      maxWidth: 1600,
      maxHeight: 1600,
      imageQuality: 80,
    );
    if (picked == null || !mounted) {
      return;
    }
    final bytes = await picked.readAsBytes();
    if (bytes.lengthInBytes > maxNoteImageSizeBytes) {
      if (messenger != null && messenger.mounted) {
        messenger
          ..hideCurrentSnackBar()
          ..showSnackBar(
            const SnackBar(
              behavior: SnackBarBehavior.floating,
              content: Text(AppStrings.imageTooLarge),
            ),
          );
      }
      return;
    }
    final lowerName = picked.name.toLowerCase();
    final contentType = lowerName.endsWith('.png')
        ? 'image/png'
        : (lowerName.endsWith('.webp') ? 'image/webp' : 'image/jpeg');

    if (messenger != null && messenger.mounted) {
      messenger
        ..hideCurrentSnackBar()
        ..showSnackBar(
          const SnackBar(
            behavior: SnackBarBehavior.floating,
            content: Text(AppStrings.uploadingImage),
          ),
        );
    }

    try {
      final uploaded = await ref
          .read(noteAttachmentsRepositoryProvider)
          .uploadNoteImage(
            noteId: noteId,
            bytes: bytes,
            contentType: contentType,
          );
      if (!mounted) {
        return;
      }
      final value = _bodyController.value;
      final insertText = '\n![image](${uploaded.url})\n';
      final cursor = value.selection.isValid
          ? value.selection.baseOffset.clamp(0, value.text.length)
          : value.text.length;
      final nextText = value.text.replaceRange(cursor, cursor, insertText);
      _bodyController.value = TextEditingValue(
        text: nextText,
        selection: TextSelection.collapsed(offset: cursor + insertText.length),
      );
      _scheduleSave();
      messenger?.hideCurrentSnackBar();
    } on Object {
      if (messenger != null && messenger.mounted) {
        messenger
          ..hideCurrentSnackBar()
          ..showSnackBar(
            const SnackBar(
              behavior: SnackBarBehavior.floating,
              content: Text(AppStrings.imageUploadFailed),
            ),
          );
      }
    }
  }

  void _syncControllersIfNeeded(NoteDetail note) {
    if (!_initializedFromNote) {
      _initializedFromNote = true;
      _titleController.text = note.title;
      _bodyController.text = note.bodyMarkdown;
      _lastSavedTitle = note.title;
      _lastSavedBody = note.bodyMarkdown;
      _lastSeenBodyLoaded = note.isBodyLoaded;
      _lastSeenVersion = note.version;
      _lastSeenUpdatedAt = note.updatedAt;
      unawaited(
        RecentItemsStore().record(
          RecentItem(
            type: RecentEntityType.note,
            id: note.id,
            projectId: note.projectId,
            title: note.title.isEmpty ? AppStrings.untitledNote : note.title,
            openedAt: DateTime.now().toUtc(),
          ),
        ),
      );
      return;
    }
    if (!note.isBodyLoaded) {
      return;
    }
    final becameLoaded = !_lastSeenBodyLoaded && note.isBodyLoaded;
    final remoteChanged =
        note.version != _lastSeenVersion ||
        note.updatedAt != _lastSeenUpdatedAt;
    if (!_isDirty &&
        !_isSaving &&
        (becameLoaded || (remoteChanged && !note.hasPendingSync))) {
      _lastSeenBodyLoaded = note.isBodyLoaded;
      _lastSeenVersion = note.version;
      _lastSeenUpdatedAt = note.updatedAt;
      if (_bodyController.text != note.bodyMarkdown) {
        _bodyController.text = note.bodyMarkdown;
        _lastSavedBody = note.bodyMarkdown;
      }
      if (_titleController.text != note.title) {
        _titleController.text = note.title;
        _lastSavedTitle = note.title;
      }
    }
  }

  void _scheduleSave() {
    _isDirty = true;
    _saveFailed = false;
    setState(() {});
    _saveTimer?.cancel();
    _saveTimer = Timer(const Duration(milliseconds: 400), _commitSave);
  }

  Future<void> _commitSave() async {
    _saveTimer?.cancel();
    if (!_isDirty) {
      return;
    }
    final nextTitle = _titleController.text.trim().isEmpty
        ? _lastSavedTitle
        : _titleController.text.trim();
    final nextBody = _bodyController.text;
    final titleChanged = nextTitle != _lastSavedTitle;
    final bodyChanged = nextBody != _lastSavedBody;
    if (!titleChanged && !bodyChanged) {
      _isDirty = false;
      if (mounted) {
        setState(() {});
      }
      return;
    }
    _isDirty = false;
    _isSaving = true;
    _saveFailed = false;
    if (mounted) {
      setState(() {});
    }
    try {
      await _notesController?.updateNote(
        noteId: _activeNoteId,
        title: titleChanged ? nextTitle : null,
        bodyMarkdown: bodyChanged ? nextBody : null,
      );
      _lastSavedTitle = nextTitle;
      _lastSavedBody = nextBody;
      _saveFailed = false;
    } on Object {
      _isDirty = true;
      _saveFailed = true;
    } finally {
      _isSaving = false;
      if (mounted) {
        setState(() {});
      }
    }
  }

  void _flushPendingSave() {
    if (!_isDirty || _isDeleted || !_lastSeenBodyLoaded) {
      return;
    }
    final nextTitle = _titleController.text.trim().isEmpty
        ? _lastSavedTitle
        : _titleController.text.trim();
    final nextBody = _bodyController.text;
    final titleChanged = nextTitle != _lastSavedTitle;
    final bodyChanged = nextBody != _lastSavedBody;
    if (!titleChanged && !bodyChanged) {
      _isDirty = false;
      return;
    }
    _isDirty = false;
    unawaited(
      _notesController
          ?.updateNote(
            noteId: _activeNoteId,
            title: titleChanged ? nextTitle : null,
            bodyMarkdown: bodyChanged ? nextBody : null,
          )
          .catchError((Object _) {}),
    );
  }

  NoteSummary _toSummary(NoteDetail note) {
    final preview = note.bodyMarkdown.length > 240
        ? note.bodyMarkdown.substring(0, 240)
        : note.bodyMarkdown;
    return NoteSummary(
      id: note.id,
      projectId: note.projectId,
      title: note.title,
      bodyPreview: preview,
      pinnedAt: note.pinnedAt,
      isContext: note.isContext,
      createdBy: note.createdBy,
      createdByLabel: note.createdByLabel,
      version: note.version,
      createdAt: note.createdAt,
      updatedAt: note.updatedAt,
      hasPendingSync: note.hasPendingSync,
    );
  }

  void _handleWikiLinkTap(
    String target,
    AsyncValue<List<NoteSummary>> projectNotesAsync,
  ) {
    if (projectNotesAsync.isLoading && !projectNotesAsync.hasValue) {
      return;
    }
    final projectNotes = projectNotesAsync.value ?? const <NoteSummary>[];
    final normalized = target.trim().toLowerCase();
    NoteSummary? match;
    for (final candidate in projectNotes) {
      if (candidate.title.trim().toLowerCase() == normalized) {
        match = candidate;
        break;
      }
    }
    if (match != null) {
      GoRouter.maybeOf(context)?.push(AppRoutes.noteDetail(match.id));
      return;
    }
    ScaffoldMessenger.maybeOf(context)
      ?..hideCurrentSnackBar()
      ..showSnackBar(
        const SnackBar(
          behavior: SnackBarBehavior.floating,
          duration: NotDuration.toast,
          content: Text(AppStrings.wikiLinkNotFound),
        ),
      );
  }

  Future<void> _showWikiLinkPicker(List<NoteSummary> projectNotes) async {
    final candidates = projectNotes
        .where((candidate) => candidate.id != widget.noteId)
        .toList();
    if (candidates.isEmpty) {
      _bodyController.value = MarkdownTextFormatter.insertWikiLink(
        _bodyController.value,
      );
      _scheduleSave();
      return;
    }
    final picked = await showNotBottomSheet<NoteSummary>(
      context: context,
      builder: (sheetContext) {
        return Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Text(
              AppStrings.selectNoteToLink,
              style: sheetContext.textTheme.headlineSmall,
            ),
            const SizedBox(height: NotSpacing.sm),
            for (final candidate in candidates)
              ListTile(
                minTileHeight: NotSizes.minTouchTarget,
                leading: const Icon(
                  LucideIcons.notebookText,
                  size: NotIconSize.md,
                ),
                title: Text(candidate.title),
                onTap: () => Navigator.of(sheetContext).pop(candidate),
              ),
          ],
        );
      },
    );
    if (picked == null) {
      return;
    }
    _bodyController.value = MarkdownTextFormatter.insertWikiLink(
      _bodyController.value,
      title: picked.title,
    );
    _scheduleSave();
  }

  Future<void> _showLinkTaskPicker({
    required NoteDetail note,
    required List<Task> projectTasks,
    required Set<String> linkedTaskIds,
  }) async {
    final candidates = projectTasks
        .where(
          (task) => task.parentId == null && !linkedTaskIds.contains(task.id),
        )
        .toList();
    final selectedTaskId = await showNotBottomSheet<String>(
      context: context,
      builder: (sheetContext) {
        return Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Text(
              AppStrings.selectTaskToLink,
              style: sheetContext.textTheme.headlineSmall,
            ),
            const SizedBox(height: NotSpacing.sm),
            if (candidates.isEmpty)
              Padding(
                padding: const EdgeInsets.symmetric(vertical: NotSpacing.md),
                child: Text(
                  AppStrings.emptyTasksTitle,
                  style: sheetContext.textTheme.bodyMedium?.copyWith(
                    color: sheetContext.colorScheme.onSurfaceVariant,
                  ),
                ),
              )
            else
              for (final task in candidates)
                ListTile(
                  minTileHeight: NotSizes.minTouchTarget,
                  leading: const Icon(
                    LucideIcons.squareCheck,
                    size: NotIconSize.md,
                  ),
                  title: Text(task.title),
                  onTap: () => Navigator.of(sheetContext).pop(task.id),
                ),
          ],
        );
      },
    );
    if (selectedTaskId == null) {
      return;
    }
    await ref
        .read(notesControllerProvider.notifier)
        .linkTaskAndNote(taskId: selectedTaskId, noteId: note.id);
  }

  Widget _buildLinkedTasksSection({
    required BuildContext context,
    required NoteDetail note,
    required List<Task> projectTasks,
    required List<TaskNoteLink> links,
    required bool isReadOnly,
  }) {
    final scheme = context.colorScheme;
    final textTheme = context.textTheme;
    final tasksById = <String, Task>{
      for (final task in projectTasks) task.id: task,
    };
    final linkedPairs = <({TaskNoteLink link, Task task})>[];
    for (final link in links) {
      final task = tasksById[link.taskId];
      if (task != null) {
        linkedPairs.add((link: link, task: task));
      }
    }
    final linkedTaskIds = links.map((link) => link.taskId).toSet();

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        const Divider(),
        const SizedBox(height: NotSpacing.sm),
        Row(
          children: [
            Icon(
              LucideIcons.link2,
              size: NotIconSize.sm,
              color: scheme.onSurfaceVariant,
            ),
            const SizedBox(width: NotSpacing.xs),
            Expanded(
              child: Text(
                AppStrings.linkedTasksLabel,
                style: textTheme.titleSmall,
              ),
            ),
            if (!isReadOnly)
              NotButton(
                label: AppStrings.linkTask,
                icon: LucideIcons.plus,
                size: NotButtonSize.sm,
                variant: NotButtonVariant.outline,
                onPressed: () => _showLinkTaskPicker(
                  note: note,
                  projectTasks: projectTasks,
                  linkedTaskIds: linkedTaskIds,
                ),
              ),
          ],
        ),
        const SizedBox(height: NotSpacing.sm),
        if (linkedPairs.isEmpty)
          Text(
            AppStrings.noLinkedTasks,
            style: textTheme.bodySmall?.copyWith(
              color: scheme.onSurfaceVariant,
            ),
          )
        else
          for (final pair in linkedPairs) ...[
            NotCard(
              size: NotCardSize.sm,
              onTap: () => showTaskDetailSheet(
                context,
                projectId: pair.task.projectId,
                taskId: pair.task.id,
                isReadOnly: isReadOnly,
              ),
              child: Row(
                children: [
                  Icon(
                    LucideIcons.squareCheck,
                    size: NotIconSize.sm,
                    color: scheme.onSurfaceVariant,
                  ),
                  const SizedBox(width: NotSpacing.sm),
                  Expanded(
                    child: Text(
                      pair.task.title,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: textTheme.bodyMedium,
                    ),
                  ),
                  if (!isReadOnly)
                    NotButton(
                      variant: NotButtonVariant.icon,
                      icon: LucideIcons.unlink,
                      semanticLabel: AppStrings.unlink,
                      onPressed: () => ref
                          .read(notesControllerProvider.notifier)
                          .unlinkTaskAndNote(pair.link.id),
                    ),
                ],
              ),
            ),
            const SizedBox(height: NotSpacing.xs),
          ],
      ],
    );
  }

  @override
  Widget build(BuildContext context) {
    final scheme = context.colorScheme;
    final textTheme = context.textTheme;
    final noteAsync = ref.watch(noteDetailProvider(_activeNoteId));
    final projects =
        ref.watch(projectsStreamProvider(includeArchived: true)).value ??
        const <Project>[];

    return PopScope(
      onPopInvokedWithResult: (didPop, result) {
        if (didPop) {
          _flushPendingSave();
        }
      },
      child: noteAsync.when(
        loading: () =>
            const Scaffold(body: Center(child: CircularProgressIndicator())),
        error: (_, _) => Scaffold(
          appBar: AppBar(),
          body: NotEmptyState(
            icon: LucideIcons.circleAlert,
            mediaVariant: NotEmptyMediaVariant.icon,
            title: AppStrings.errorUnknown,
            description: AppStrings.errorLoadNotes,
            actionLabel: AppStrings.retry,
            onAction: () => ref.invalidate(noteDetailProvider(_activeNoteId)),
          ),
        ),
        data: (note) {
          if (note == null) {
            return Scaffold(
              appBar: AppBar(),
              body: const NotEmptyState(
                icon: LucideIcons.fileX,
                mediaVariant: NotEmptyMediaVariant.icon,
                title: AppStrings.noteNotFound,
                description: AppStrings.errorNotFound,
              ),
            );
          }

          _syncControllersIfNeeded(note);
          final isProjectArchived = projects.any(
            (project) =>
                project.id == note.projectId && project.archivedAt != null,
          );
          final isReadOnly =
              isProjectArchived || (!note.isBodyLoaded && !_lastSeenBodyLoaded);
          final effectiveMode = isReadOnly && _mode == NoteEditorMode.edit
              ? NoteEditorMode.read
              : _mode;
          _bodyController.livePreviewEnabled =
              effectiveMode == NoteEditorMode.edit;
          final projectTasks =
              ref.watch(projectTasksProvider(note.projectId)).value ??
              const <Task>[];
          final projectNotesAsync = ref.watch(
            projectNotesProvider(note.projectId),
          );
          final projectNotes = projectNotesAsync.value ?? const <NoteSummary>[];
          final links =
              ref.watch(noteLinksProvider(note.id)).value ??
              const <TaskNoteLink>[];
          final statusText = _saveFailed
              ? AppStrings.saveFailed
              : (_isSaving || _isDirty
                    ? AppStrings.savingLabel
                    : AppStrings.savedLabel);

          return Scaffold(
            appBar: AppBar(
              title: Row(
                children: [
                  Flexible(
                    child: Text(
                      isReadOnly ? AppStrings.archivedLabel : statusText,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: textTheme.labelLarge?.copyWith(
                        color: _saveFailed
                            ? scheme.error
                            : scheme.onSurfaceVariant,
                      ),
                    ),
                  ),
                  if (_saveFailed && !isReadOnly)
                    NotButton(
                      label: AppStrings.retry,
                      size: NotButtonSize.sm,
                      variant: NotButtonVariant.link,
                      onPressed: _commitSave,
                    ),
                ],
              ),
              actions: [
                Center(
                  child: NoteModePill(
                    selected: effectiveMode,
                    editEnabled: !isReadOnly,
                    onChanged: (nextMode) {
                      if (isReadOnly && nextMode == NoteEditorMode.edit) {
                        return;
                      }
                      unawaited(_commitSave());
                      setState(() => _mode = nextMode);
                    },
                  ),
                ),
                if (effectiveMode == NoteEditorMode.read &&
                    parseMarkdownHeadings(_bodyController.text).isNotEmpty)
                  NotButton(
                    variant: NotButtonVariant.icon,
                    icon: LucideIcons.listTree,
                    semanticLabel: AppStrings.noteOutlineTitle,
                    onPressed: () async {
                      final disableAnimations = MediaQuery.disableAnimationsOf(
                        context,
                      );
                      final headings = parseMarkdownHeadings(
                        _bodyController.text,
                      );
                      final selected = await showNoteOutlineSheet(
                        context,
                        headings: headings,
                      );
                      if (selected == null ||
                          !mounted ||
                          !_readScrollController.hasClients) {
                        return;
                      }
                      final targetOffset =
                          _readScrollController.position.maxScrollExtent *
                          selected.relativeOffset;
                      if (disableAnimations) {
                        _readScrollController.jumpTo(targetOffset);
                      } else {
                        unawaited(
                          _readScrollController.animateTo(
                            targetOffset,
                            duration: NotDuration.normal,
                            curve: NotCurves.standard,
                          ),
                        );
                      }
                    },
                  ),
                NotButton(
                  variant: NotButtonVariant.icon,
                  icon: LucideIcons.history,
                  semanticLabel: AppStrings.noteRevisionsTitle,
                  onPressed: () async {
                    final restored = await showNoteRevisionsSheet(
                      context,
                      noteId: note.id,
                      currentVersion: note.version,
                    );
                    if (restored == true && mounted) {
                      _initializedFromNote = false;
                      ref.invalidate(noteDetailProvider(_activeNoteId));
                      unawaited(
                        _notesController?.fetchNoteDetail(_activeNoteId),
                      );
                    }
                  },
                ),
                NotButton(
                  variant: NotButtonVariant.icon,
                  icon: LucideIcons.ellipsisVertical,
                  semanticLabel: AppStrings.noteActionsLabel,
                  onPressed: () => showNoteActionsSheet(
                    context,
                    note: _toSummary(note),
                    fullMarkdown: note.isBodyLoaded
                        ? _bodyController.text
                        : null,
                    isReadOnly: isProjectArchived,
                    exportMarkdownFile: widget.exportMarkdownFile,
                    onDeleted: () {
                      _isDeleted = true;
                      _isDirty = false;
                      _saveTimer?.cancel();
                      if (mounted) {
                        GoRouter.maybeOf(context)?.pop();
                      }
                    },
                  ),
                ),
              ],
            ),
            body: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                if (isReadOnly)
                  Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: NotSpacing.lg,
                      vertical: NotSpacing.xs,
                    ),
                    color: scheme.surfaceContainerHighest,
                    child: Text(
                      AppStrings.projectArchivedReadOnlyError,
                      style: textTheme.bodySmall?.copyWith(
                        color: scheme.onSurfaceVariant,
                      ),
                    ),
                  ),
                Expanded(
                  child: switch (effectiveMode) {
                    NoteEditorMode.read => SingleChildScrollView(
                      controller: _readScrollController,
                      padding: EdgeInsets.fromLTRB(
                        NotSpacing.lg,
                        NotSpacing.xs,
                        NotSpacing.lg,
                        MediaQuery.paddingOf(context).bottom + NotSpacing.xl,
                      ),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: [
                          Text(
                            _titleController.text.isEmpty
                                ? AppStrings.untitledNote
                                : _titleController.text,
                            style: textTheme.headlineMedium,
                          ),
                          if (note.pinnedAt != null ||
                              note.createdBy == 'agent') ...[
                            const SizedBox(height: NotSpacing.xs),
                            Wrap(
                              spacing: NotSpacing.xs,
                              runSpacing: NotSpacing.xs,
                              children: [
                                if (note.pinnedAt != null)
                                  const NotBadge(
                                    icon: LucideIcons.pin,
                                    label: AppStrings.pinnedLabel,
                                    variant: NotBadgeVariant.primarySoft,
                                  ),
                                if (note.createdBy == 'agent')
                                  NotBadge(
                                    icon: LucideIcons.bot,
                                    label:
                                        note.createdByLabel ??
                                        AppStrings.agentLabel,
                                    variant: NotBadgeVariant.agent,
                                  ),
                              ],
                            ),
                          ],
                          const SizedBox(height: NotSpacing.md),
                          NotMarkdownView(
                            markdown: _bodyController.text,
                            enableLigatures: ref.watch(
                              codeLigaturesSettingProvider,
                            ),
                            codeThemePreset: ref.watch(
                              codeThemePresetSettingProvider,
                            ),
                            onWikiLinkTap: (target) =>
                                _handleWikiLinkTap(target, projectNotesAsync),
                            onAnchorTap: (anchor) {
                              if (!_readScrollController.hasClients) {
                                return;
                              }
                              final normalized = slugifyMarkdownHeading(anchor);
                              final headings = parseMarkdownHeadings(
                                _bodyController.text,
                              );
                              for (final heading in headings) {
                                if (slugifyMarkdownHeading(heading.text) ==
                                    normalized) {
                                  final targetOffset =
                                      _readScrollController
                                          .position
                                          .maxScrollExtent *
                                      heading.relativeOffset;
                                  if (MediaQuery.disableAnimationsOf(context)) {
                                    _readScrollController.jumpTo(targetOffset);
                                  } else {
                                    unawaited(
                                      _readScrollController.animateTo(
                                        targetOffset,
                                        duration: NotDuration.normal,
                                        curve: NotCurves.standard,
                                      ),
                                    );
                                  }
                                  break;
                                }
                              }
                            },
                            onChecklistToggle: isReadOnly
                                ? null
                                : (index) {
                                    final next = toggleMarkdownChecklistAt(
                                      _bodyController.text,
                                      index,
                                    );
                                    if (next != _bodyController.text) {
                                      _bodyController.text = next;
                                      _scheduleSave();
                                    }
                                  },
                            onExternalLinkTap: (url) {
                              unawaited(
                                Clipboard.setData(ClipboardData(text: url)),
                              );
                              ScaffoldMessenger.maybeOf(context)
                                ?..hideCurrentSnackBar()
                                ..showSnackBar(
                                  const SnackBar(
                                    behavior: SnackBarBehavior.floating,
                                    duration: NotDuration.toast,
                                    content: Text(
                                      AppStrings.externalLinkCopied,
                                    ),
                                  ),
                                );
                            },
                            imageLoader: (url) => ref
                                .read(noteAttachmentsRepositoryProvider)
                                .fetchAttachmentBytes(url),
                          ),
                          const SizedBox(height: NotSpacing.xl),
                          _buildLinkedTasksSection(
                            context: context,
                            note: note,
                            projectTasks: projectTasks,
                            links: links,
                            isReadOnly: isReadOnly,
                          ),
                        ],
                      ),
                    ),
                    NoteEditorMode.edit => Column(
                      children: [
                        Expanded(
                          child: Padding(
                            padding: const EdgeInsets.symmetric(
                              horizontal: NotSpacing.lg,
                            ),
                            child: Column(
                              children: [
                                NotInput(
                                  controller: _titleController,
                                  label: AppStrings.noteTitleLabel,
                                  hintText: AppStrings.untitledNote,
                                  onChanged: (_) => _scheduleSave(),
                                ),
                                const SizedBox(height: NotSpacing.sm),
                                Expanded(
                                  child: TextField(
                                    controller: _bodyController,
                                    expands: true,
                                    maxLines: null,
                                    minLines: null,
                                    textAlignVertical: TextAlignVertical.top,
                                    onChanged: (_) {
                                      setState(
                                        () => _wikiLinkTrigger =
                                            detectWikiLinkTrigger(
                                              _bodyController.value,
                                            ),
                                      );
                                      _scheduleSave();
                                    },
                                    decoration: const InputDecoration(
                                      border: InputBorder.none,
                                      hintText: AppStrings.noteBodyHint,
                                    ),
                                  ),
                                ),
                              ],
                            ),
                          ),
                        ),
                        if (!isReadOnly && _wikiLinkTrigger != null)
                          Builder(
                            builder: (context) {
                              final trigger = _wikiLinkTrigger!;
                              final query = trigger.query.trim().toLowerCase();
                              final suggestions = projectNotes
                                  .where(
                                    (candidate) =>
                                        candidate.id != note.id &&
                                        (query.isEmpty ||
                                            candidate.title
                                                .toLowerCase()
                                                .contains(query)),
                                  )
                                  .take(5)
                                  .toList();
                              if (suggestions.isEmpty) {
                                return const SizedBox.shrink();
                              }
                              return Container(
                                margin: const EdgeInsets.symmetric(
                                  horizontal: NotSpacing.sm,
                                ),
                                decoration: BoxDecoration(
                                  color: scheme.surfaceContainerLow,
                                  borderRadius: const BorderRadius.vertical(
                                    top: Radius.circular(NotRadius.xl2),
                                  ),
                                  border: Border.all(
                                    color: scheme.outlineVariant.withValues(
                                      alpha: 0.8,
                                    ),
                                  ),
                                  boxShadow: NotShadows.floating(scheme),
                                ),
                                clipBehavior: Clip.antiAlias,
                                constraints: const BoxConstraints(
                                  maxHeight: 180,
                                ),
                                child: ListView.separated(
                                  shrinkWrap: true,
                                  itemCount: suggestions.length,
                                  separatorBuilder: (_, _) => Divider(
                                    height: 1,
                                    indent: NotSpacing.md,
                                    endIndent: NotSpacing.md,
                                    color: scheme.outlineVariant.withValues(
                                      alpha: 0.6,
                                    ),
                                  ),
                                  itemBuilder: (context, index) {
                                    final item = suggestions[index];
                                    return ListTile(
                                      minTileHeight: NotSizes.minTouchTarget,
                                      dense: true,
                                      leading: Icon(
                                        LucideIcons.link2,
                                        size: NotIconSize.xs,
                                        color: scheme.onSurfaceVariant,
                                      ),
                                      title: Text(
                                        item.title,
                                        maxLines: 1,
                                        overflow: TextOverflow.ellipsis,
                                      ),
                                      onTap: () {
                                        _bodyController.value =
                                            applyWikiLinkCompletion(
                                              _bodyController.value,
                                              trigger,
                                              item.title,
                                            );
                                        setState(() => _wikiLinkTrigger = null);
                                        _scheduleSave();
                                      },
                                    );
                                  },
                                ),
                              );
                            },
                          ),
                        if (!isReadOnly)
                          MarkdownToolbar(
                            controller: _bodyController,
                            onChanged: _scheduleSave,
                            onPickWikiLink: () =>
                                _showWikiLinkPicker(projectNotes),
                            onPickImage: () =>
                                unawaited(_pickAndInsertImage(note.id)),
                          ),
                      ],
                    ),
                    NoteEditorMode.source => SafeArea(
                      top: false,
                      child: Padding(
                        padding: const EdgeInsets.symmetric(
                          horizontal: NotSpacing.lg,
                        ),
                        child: Column(
                          children: [
                            NotInput(
                              controller: _titleController,
                              label: AppStrings.noteTitleLabel,
                              hintText: AppStrings.untitledNote,
                              enabled: !isReadOnly,
                              onChanged: (_) => _scheduleSave(),
                            ),
                            const SizedBox(height: NotSpacing.sm),
                            Expanded(
                              child: TextField(
                                controller: _bodyController,
                                readOnly: isReadOnly,
                                expands: true,
                                maxLines: null,
                                minLines: null,
                                textAlignVertical: TextAlignVertical.top,
                                onChanged: (_) => _scheduleSave(),
                                style: textTheme.bodyMedium?.copyWith(
                                  fontFamily: 'monospace',
                                ),
                                decoration: const InputDecoration(
                                  border: InputBorder.none,
                                ),
                              ),
                            ),
                          ],
                        ),
                      ),
                    ),
                  },
                ),
              ],
            ),
          );
        },
      ),
    );
  }
}
