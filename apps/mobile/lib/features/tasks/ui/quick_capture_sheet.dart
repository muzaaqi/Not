import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:material_ui/material_ui.dart';

import '../../../core/strings/app_strings.dart';
import '../../../core/theme/theme.dart';
import '../../../core/widgets/widgets.dart';
import '../../notes/providers/notes_providers.dart';
import '../../projects/data/project_model.dart';
import '../../projects/providers/projects_providers.dart';
import '../data/project_shortcut_parser.dart';
import '../data/task_model.dart';
import '../providers/tasks_providers.dart';

Future<Task?> showQuickCaptureSheet(
  BuildContext context, {
  String? initialProjectId,
  String? initialTitle,
  String? initialBody,
  bool initialIsNote = false,
}) {
  final hostMessenger = ScaffoldMessenger.maybeOf(context);
  return showNotBottomSheet<Task>(
    context: context,
    title: AppStrings.quickCapture,
    builder: (sheetContext) {
      return _QuickCaptureSheetBody(
        initialProjectId: initialProjectId,
        initialTitle: initialTitle,
        initialBody: initialBody,
        initialIsNote: initialIsNote,
        hostMessenger: hostMessenger,
      );
    },
  );
}

class _QuickCaptureSheetBody extends ConsumerStatefulWidget {
  const _QuickCaptureSheetBody({
    this.initialProjectId,
    this.initialTitle,
    this.initialBody,
    this.initialIsNote = false,
    this.hostMessenger,
  });

  final String? initialProjectId;
  final String? initialTitle;
  final String? initialBody;
  final bool initialIsNote;
  final ScaffoldMessengerState? hostMessenger;

  @override
  ConsumerState<_QuickCaptureSheetBody> createState() =>
      _QuickCaptureSheetBodyState();
}

enum _QuickCaptureType { task, note }

class _QuickCaptureSheetBodyState
    extends ConsumerState<_QuickCaptureSheetBody> {
  final TextEditingController _titleController = TextEditingController();
  late _QuickCaptureType _type;
  String? _selectedProjectId;
  String? _matchedShortcutToken;
  bool _manualProjectOverride = false;
  String? _errorText;
  bool _isSubmitting = false;

  @override
  void initState() {
    super.initState();
    _type = widget.initialIsNote
        ? _QuickCaptureType.note
        : _QuickCaptureType.task;
    if (widget.initialTitle != null && widget.initialTitle!.isNotEmpty) {
      _titleController.text = widget.initialTitle!;
    }
  }

  @override
  void dispose() {
    _titleController.dispose();
    super.dispose();
  }

  String? _resolveProjectId(List<Project> projects) {
    if (projects.isEmpty) {
      return null;
    }
    if (_selectedProjectId != null &&
        projects.any((project) => project.id == _selectedProjectId)) {
      return _selectedProjectId;
    }
    if (widget.initialProjectId != null &&
        projects.any((project) => project.id == widget.initialProjectId)) {
      return widget.initialProjectId;
    }
    for (final project in projects) {
      if (project.isInbox) {
        return project.id;
      }
    }
    return projects.first.id;
  }

  Future<void> _submit(String? targetProjectId, List<Project> projects) async {
    if (_isSubmitting) {
      return;
    }
    final rawTitle = _titleController.text.trim();
    final shortcut = parseProjectShortcut(rawTitle, projects);
    final effectiveTitle = shortcut?.cleanedTitle ?? rawTitle;
    final effectiveProjectId = shortcut != null && !_manualProjectOverride
        ? shortcut.project.id
        : targetProjectId;
    if (effectiveTitle.isEmpty) {
      setState(
        () => _errorText = _type == _QuickCaptureType.note
            ? AppStrings.noteTitleRequired
            : AppStrings.taskTitleRequired,
      );
      return;
    }
    if (effectiveProjectId == null) {
      return;
    }

    setState(() {
      _errorText = null;
      _isSubmitting = true;
    });

    try {
      if (_type == _QuickCaptureType.note) {
        await ref
            .read(notesControllerProvider.notifier)
            .createNote(
              projectId: effectiveProjectId,
              title: effectiveTitle,
              bodyMarkdown: widget.initialBody ?? '',
            );
        if (!mounted) {
          return;
        }
        Navigator.of(context).pop();
        if (widget.hostMessenger != null && widget.hostMessenger!.mounted) {
          widget.hostMessenger!
            ..hideCurrentSnackBar()
            ..showSnackBar(
              const SnackBar(content: Text(AppStrings.noteCreated)),
            );
        }
        return;
      }
      final created = await ref
          .read(tasksControllerProvider.notifier)
          .createTask(
            projectId: effectiveProjectId,
            title: effectiveTitle,
            description: widget.initialBody ?? '',
          );
      if (!mounted) {
        return;
      }
      Navigator.of(context).pop(created);
      if (widget.hostMessenger != null && widget.hostMessenger!.mounted) {
        widget.hostMessenger!
          ..hideCurrentSnackBar()
          ..showSnackBar(const SnackBar(content: Text(AppStrings.taskCreated)));
      }
    } on Object {
      if (!mounted) {
        return;
      }
      setState(() {
        _errorText = AppStrings.errorUnknown;
        _isSubmitting = false;
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    final textTheme = context.textTheme;
    final projectsAsync = ref.watch(
      projectsStreamProvider(includeArchived: false),
    );
    final projects = projectsAsync.value ?? const <Project>[];
    final selectedProjectId = _resolveProjectId(projects);
    final selectedIsInbox =
        selectedProjectId != null &&
        projects.any(
          (project) => project.id == selectedProjectId && project.isInbox,
        );

    final isNote = _type == _QuickCaptureType.note;

    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        NotSegmentedControl<_QuickCaptureType>(
          selected: _type,
          onChanged: (nextType) {
            setState(() {
              _type = nextType;
              _errorText = null;
            });
          },
          segments: const [
            NotSegment<_QuickCaptureType>(
              value: _QuickCaptureType.task,
              label: AppStrings.quickCaptureTypeTask,
              icon: LucideIcons.squareCheck,
            ),
            NotSegment<_QuickCaptureType>(
              value: _QuickCaptureType.note,
              label: AppStrings.quickCaptureTypeNote,
              icon: LucideIcons.notebookPen,
            ),
          ],
        ),
        const SizedBox(height: NotSpacing.md),
        NotInput(
          label: isNote ? AppStrings.noteTitleLabel : AppStrings.taskTitleLabel,
          controller: _titleController,
          hintText: isNote ? AppStrings.untitledNote : AppStrings.taskTitleHint,
          errorText: _errorText,
          autofocus: true,
          textInputAction: TextInputAction.done,
          onChanged: (value) {
            final shortcut = parseProjectShortcut(value, projects);
            setState(() {
              if (_errorText != null) {
                _errorText = null;
              }
              if (shortcut != null) {
                if (shortcut.matchedToken != _matchedShortcutToken) {
                  _matchedShortcutToken = shortcut.matchedToken;
                  _manualProjectOverride = false;
                }
                if (!_manualProjectOverride) {
                  _selectedProjectId = shortcut.project.id;
                }
              } else {
                _matchedShortcutToken = null;
              }
            });
          },
          onSubmitted: (_) => _submit(selectedProjectId, projects),
        ),
        if (_matchedShortcutToken != null) ...[
          const SizedBox(height: NotSpacing.xs),
          Align(
            alignment: Alignment.centerLeft,
            child: NotBadge(
              label:
                  '${AppStrings.shortcutMatchedPrefix} ${projects.firstWhere((project) => project.id == selectedProjectId, orElse: () => projects.first).name}',
              icon: LucideIcons.hash,
              variant: NotBadgeVariant.primarySoft,
            ),
          ),
        ],
        const SizedBox(height: NotSpacing.lg),
        Text(AppStrings.projectLabel, style: textTheme.labelLarge),
        if (selectedIsInbox) ...[
          const SizedBox(height: NotSpacing.xxs),
          Text(
            AppStrings.quickCaptureProjectHelper,
            style: textTheme.bodySmall,
          ),
        ],
        const SizedBox(height: NotSpacing.sm),
        if (projectsAsync.isLoading && projects.isEmpty)
          const Padding(
            padding: EdgeInsets.symmetric(vertical: NotSpacing.sm),
            child: Center(child: CircularProgressIndicator()),
          )
        else if (projectsAsync.hasError && projects.isEmpty)
          Text(
            AppStrings.errorLoadProjects,
            style: textTheme.bodySmall?.copyWith(
              color: context.colorScheme.error,
            ),
          )
        else if (projects.isNotEmpty && selectedProjectId != null)
          NotFilterBar<String>(
            variant: NotFilterVariant.outline,
            selected: selectedProjectId,
            onSelected: (projectId) {
              setState(() {
                _selectedProjectId = projectId;
                _manualProjectOverride = true;
              });
            },
            options: [
              for (final project in projects)
                NotFilterOption<String>(
                  value: project.id,
                  label: project.name,
                  icon: project.isInbox
                      ? LucideIcons.inbox
                      : LucideIcons.folderKanban,
                ),
            ],
          ),
        const SizedBox(height: NotSpacing.xl),
        Row(
          children: [
            NotButton(
              label: AppStrings.cancel,
              variant: NotButtonVariant.outline,
              onPressed: _isSubmitting
                  ? null
                  : () => Navigator.of(context).pop(),
            ),
            const SizedBox(width: NotSpacing.sm),
            Expanded(
              child: NotButton(
                label: isNote ? AppStrings.createNote : AppStrings.addTask,
                icon: LucideIcons.plus,
                expand: true,
                isLoading: _isSubmitting,
                onPressed: selectedProjectId == null
                    ? null
                    : () => _submit(selectedProjectId, projects),
              ),
            ),
          ],
        ),
      ],
    );
  }
}
