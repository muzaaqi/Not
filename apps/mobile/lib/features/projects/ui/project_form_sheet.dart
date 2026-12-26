import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../../core/strings/app_strings.dart';
import '../../../core/theme/theme.dart';
import '../../../core/widgets/widgets.dart';
import '../data/project_model.dart';
import '../providers/projects_providers.dart';

Future<Project?> showCreateProjectSheet(BuildContext context) {
  return showNotBottomSheet<Project>(
    context: context,
    title: AppStrings.createProject,
    builder: (sheetContext) => const _ProjectFormSheetBody(),
  );
}

Future<bool?> showRenameProjectSheet(
  BuildContext context, {
  required Project project,
}) {
  return showNotBottomSheet<bool>(
    context: context,
    title: AppStrings.renameProject,
    builder: (sheetContext) => _ProjectFormSheetBody(existingProject: project),
  );
}

class _ProjectFormSheetBody extends ConsumerStatefulWidget {
  const _ProjectFormSheetBody({this.existingProject});

  final Project? existingProject;

  @override
  ConsumerState<_ProjectFormSheetBody> createState() =>
      _ProjectFormSheetBodyState();
}

class _ProjectFormSheetBodyState extends ConsumerState<_ProjectFormSheetBody> {
  late final TextEditingController _nameController;
  String? _errorText;
  bool _isSubmitting = false;

  bool get _isRename => widget.existingProject != null;

  @override
  void initState() {
    super.initState();
    _nameController = TextEditingController(
      text: widget.existingProject?.name ?? '',
    );
  }

  @override
  void dispose() {
    _nameController.dispose();
    super.dispose();
  }

  Future<void> _submit() async {
    if (_isSubmitting) {
      return;
    }
    final trimmed = _nameController.text.trim();
    if (trimmed.isEmpty) {
      setState(() => _errorText = AppStrings.projectNameRequired);
      return;
    }

    setState(() {
      _errorText = null;
      _isSubmitting = true;
    });

    try {
      final controller = ref.read(projectsControllerProvider.notifier);
      if (_isRename) {
        await controller.updateProject(
          projectId: widget.existingProject!.id,
          name: trimmed,
        );
        if (!mounted) {
          return;
        }
        Navigator.of(context).pop(true);
        return;
      }

      final created = await controller.createProject(name: trimmed);
      if (!mounted) {
        return;
      }
      Navigator.of(context).pop(created);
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
    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        NotInput(
          label: AppStrings.projectNameLabel,
          controller: _nameController,
          hintText: AppStrings.projectNameHint,
          errorText: _errorText,
          autofocus: true,
          textInputAction: TextInputAction.done,
          onChanged: (_) {
            if (_errorText != null) {
              setState(() => _errorText = null);
            }
          },
          onSubmitted: (_) => _submit(),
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
                label: _isRename ? AppStrings.save : AppStrings.createProject,
                expand: true,
                isLoading: _isSubmitting,
                onPressed: _submit,
              ),
            ),
          ],
        ),
      ],
    );
  }
}
