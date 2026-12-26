import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:material_ui/material_ui.dart';

import '../../../core/strings/app_strings.dart';
import '../../../core/theme/theme.dart';
import '../../../core/widgets/widgets.dart';
import '../../notes/providers/notes_providers.dart';
import '../../projects/data/project_model.dart';
import '../../projects/providers/projects_providers.dart';
import '../data/task_model.dart';
import '../providers/tasks_providers.dart';

Future<Task?> showQuickCaptureSheet(
  BuildContext context, {
  String? initialProjectId,
}) {
  final hostMessenger = ScaffoldMessenger.maybeOf(context);
  return showNotBottomSheet<Task>(
    context: context,
    title: AppStrings.quickCapture,
    builder: (sheetContext) {
      return _QuickCaptureSheetBody(
        initialProjectId: initialProjectId,
        hostMessenger: hostMessenger,
      );
    },
  );
}

class _QuickCaptureSheetBody extends ConsumerStatefulWidget {
  const _QuickCaptureSheetBody({this.initialProjectId, this.hostMessenger});

  final String? initialProjectId;
  final ScaffoldMessengerState? hostMessenger;

  @override
  ConsumerState<_QuickCaptureSheetBody> createState() =>
      _QuickCaptureSheetBodyState();
}

enum _QuickCaptureType { task, note }

class _QuickCaptureSheetBodyState
    extends ConsumerState<_QuickCaptureSheetBody> {
  final TextEditingController _titleController = TextEditingController();
  _QuickCaptureType _type = _QuickCaptureType.task;
  String? _selectedProjectId;
  String? _errorText;
  bool _isSubmitting = false;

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

  Future<void> _submit(String? targetProjectId) async {
    if (_isSubmitting) {
      return;
    }
    final trimmed = _titleController.text.trim();
    if (trimmed.isEmpty) {
      setState(
        () => _errorText = _type == _QuickCaptureType.note
            ? AppStrings.noteTitleRequired
            : AppStrings.taskTitleRequired,
      );
      return;
    }
    if (targetProjectId == null) {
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
            .createNote(projectId: targetProjectId, title: trimmed);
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
          .createTask(projectId: targetProjectId, title: trimmed);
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
          onChanged: (_) {
            if (_errorText != null) {
              setState(() => _errorText = null);
            }
          },
          onSubmitted: (_) => _submit(selectedProjectId),
        ),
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
              setState(() => _selectedProjectId = projectId);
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
                    : () => _submit(selectedProjectId),
              ),
            ),
          ],
        ),
      ],
    );
  }
}
