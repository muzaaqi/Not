import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:material_ui/material_ui.dart';

import '../../../core/router/app_routes.dart';
import '../../../core/strings/app_strings.dart';
import '../../../core/theme/theme.dart';
import '../../../core/widgets/widgets.dart';
import '../../projects/data/project_model.dart';
import '../../projects/providers/projects_providers.dart';
import '../data/note_model.dart';
import '../data/note_templates.dart';
import '../providers/notes_providers.dart';

Future<NoteDetail?> showCreateNoteSheet(
  BuildContext context, {
  String? initialProjectId,
}) {
  final router = GoRouter.maybeOf(context);
  final hostMessenger = ScaffoldMessenger.maybeOf(context);
  return showNotBottomSheet<NoteDetail>(
    context: context,
    title: AppStrings.createNote,
    builder: (sheetContext) {
      return _CreateNoteSheetBody(
        initialProjectId: initialProjectId,
        router: router,
        hostMessenger: hostMessenger,
      );
    },
  );
}

class _CreateNoteSheetBody extends ConsumerStatefulWidget {
  const _CreateNoteSheetBody({
    this.initialProjectId,
    this.router,
    this.hostMessenger,
  });

  final String? initialProjectId;
  final GoRouter? router;
  final ScaffoldMessengerState? hostMessenger;

  @override
  ConsumerState<_CreateNoteSheetBody> createState() =>
      _CreateNoteSheetBodyState();
}

class _CreateNoteSheetBodyState extends ConsumerState<_CreateNoteSheetBody> {
  final TextEditingController _titleController = TextEditingController();
  String? _selectedProjectId;
  NotCardColor? _selectedColor;
  NoteTemplateKind _template = NoteTemplateKind.blank;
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
    if (_isSubmitting || targetProjectId == null) {
      return;
    }
    final trimmed = _titleController.text.trim();
    if (trimmed.isEmpty) {
      setState(() => _errorText = AppStrings.errorValidation);
      return;
    }

    setState(() {
      _errorText = null;
      _isSubmitting = true;
    });

    try {
      final created = await ref
          .read(notesControllerProvider.notifier)
          .createNote(
            projectId: targetProjectId,
            title: trimmed,
            bodyMarkdown: buildNoteTemplateMarkdown(_template),
            color: _selectedColor,
          );
      if (!mounted) {
        return;
      }
      Navigator.of(context).pop(created);
      if (widget.hostMessenger != null && widget.hostMessenger!.mounted) {
        widget.hostMessenger!
          ..hideCurrentSnackBar()
          ..showSnackBar(
            const SnackBar(
              behavior: SnackBarBehavior.floating,
              duration: NotDuration.toast,
              content: Text(AppStrings.noteCreated),
            ),
          );
      }
      widget.router?.push(AppRoutes.noteDetail(created.id));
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

    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        NotInput(
          label: AppStrings.noteTitleLabel,
          controller: _titleController,
          hintText: AppStrings.untitledNote,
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
        NotColorSwatchPicker(
          selectedColor: _selectedColor,
          enabled: !_isSubmitting,
          onSelected: (color) => setState(() => _selectedColor = color),
        ),
        const SizedBox(height: NotSpacing.lg),
        Text(AppStrings.noteTemplateLabel, style: textTheme.labelLarge),
        const SizedBox(height: NotSpacing.sm),
        NotFilterBar<NoteTemplateKind>(
          variant: NotFilterVariant.outline,
          selected: _template,
          onSelected: (template) => setState(() => _template = template),
          options: const [
            NotFilterOption<NoteTemplateKind>(
              value: NoteTemplateKind.blank,
              label: AppStrings.noteTemplateBlank,
              icon: LucideIcons.file,
            ),
            NotFilterOption<NoteTemplateKind>(
              value: NoteTemplateKind.lecture,
              label: AppStrings.noteTemplateLecture,
              icon: LucideIcons.graduationCap,
            ),
            NotFilterOption<NoteTemplateKind>(
              value: NoteTemplateKind.technicalDecision,
              label: AppStrings.noteTemplateDecision,
              icon: LucideIcons.gitBranch,
            ),
            NotFilterOption<NoteTemplateKind>(
              value: NoteTemplateKind.meeting,
              label: AppStrings.noteTemplateMeeting,
              icon: LucideIcons.users,
            ),
          ],
        ),
        if (widget.initialProjectId == null && projects.isNotEmpty) ...[
          const SizedBox(height: NotSpacing.lg),
          Text(AppStrings.projectLabel, style: textTheme.labelLarge),
          const SizedBox(height: NotSpacing.sm),
          NotFilterBar<String>(
            variant: NotFilterVariant.outline,
            selected: selectedProjectId!,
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
        ],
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
                label: AppStrings.createNote,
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
