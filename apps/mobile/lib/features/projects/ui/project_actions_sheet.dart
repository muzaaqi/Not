import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:material_ui/material_ui.dart';

import '../../../core/strings/app_strings.dart';
import '../../../core/theme/theme.dart';
import '../../../core/widgets/widgets.dart';
import '../data/project_model.dart';
import '../providers/projects_providers.dart';
import 'project_form_sheet.dart';

Future<void> showProjectActionsSheet(
  BuildContext context, {
  required Project project,
}) {
  return showNotBottomSheet<void>(
    context: context,
    title: project.name,
    builder: (sheetContext) {
      return _ProjectActionsSheetBody(
        project: project,
        hostContext: context,
      );
    },
  );
}

class _ProjectActionsSheetBody extends ConsumerWidget {
  const _ProjectActionsSheetBody({
    required this.project,
    required this.hostContext,
  });

  final Project project;
  final BuildContext hostContext;

  Future<void> _togglePin(BuildContext context, WidgetRef ref) async {
    final controller = ref.read(projectsControllerProvider.notifier);
    final shouldPin = project.pinnedAt == null;
    Navigator.of(context).pop();
    await controller.updateProject(projectId: project.id, pinned: shouldPin);
  }

  Future<void> _openRename(BuildContext context) async {
    Navigator.of(context).pop();
    if (!hostContext.mounted) {
      return;
    }
    await showRenameProjectSheet(hostContext, project: project);
  }

  Future<void> _toggleArchive(BuildContext context, WidgetRef ref) async {
    final controller = ref.read(projectsControllerProvider.notifier);
    final shouldArchive = project.archivedAt == null;
    Navigator.of(context).pop();
    await controller.updateProject(
      projectId: project.id,
      archived: shouldArchive,
    );
    if (!hostContext.mounted) {
      return;
    }
    showNotUndoToast(
      hostContext,
      message: shouldArchive
          ? AppStrings.projectArchived
          : AppStrings.projectUnarchived,
      onUndo: () {
        controller.updateProject(
          projectId: project.id,
          archived: !shouldArchive,
        );
      },
    );
  }

  Future<void> _confirmDelete(BuildContext context, WidgetRef ref) async {
    final controller = ref.read(projectsControllerProvider.notifier);
    Navigator.of(context).pop();
    if (!hostContext.mounted) {
      return;
    }
    final confirmed = await showDialog<bool>(
      context: hostContext,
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
    if (!hostContext.mounted) {
      return;
    }
    ScaffoldMessenger.of(hostContext)
      ..hideCurrentSnackBar()
      ..showSnackBar(const SnackBar(content: Text(AppStrings.projectDeleted)));
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final scheme = context.colorScheme;
    final isPinned = project.pinnedAt != null;
    final isArchived = project.archivedAt != null;

    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        _ActionRow(
          icon: isPinned ? LucideIcons.pinOff : LucideIcons.pin,
          label: isPinned ? AppStrings.unpin : AppStrings.pin,
          onTap: () => _togglePin(context, ref),
        ),
        if (!isArchived)
          _ActionRow(
            icon: LucideIcons.pencil,
            label: AppStrings.renameProject,
            onTap: () => _openRename(context),
          ),
        if (!project.isInbox) ...[
          _ActionRow(
            icon: isArchived
                ? LucideIcons.archiveRestore
                : LucideIcons.archive,
            label: isArchived ? AppStrings.unarchive : AppStrings.archive,
            onTap: () => _toggleArchive(context, ref),
          ),
          _ActionRow(
            icon: LucideIcons.trash2,
            label: AppStrings.delete,
            color: scheme.error,
            onTap: () => _confirmDelete(context, ref),
          ),
        ],
      ],
    );
  }
}

class _ActionRow extends StatelessWidget {
  const _ActionRow({
    required this.icon,
    required this.label,
    required this.onTap,
    this.color,
  });

  final IconData icon;
  final String label;
  final VoidCallback onTap;
  final Color? color;

  @override
  Widget build(BuildContext context) {
    final foreground = color ?? context.colorScheme.onSurface;
    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(NotRadius.xl2),
      child: ConstrainedBox(
        constraints: const BoxConstraints(minHeight: NotSizes.minTouchTarget),
        child: Padding(
          padding: const EdgeInsets.symmetric(
            horizontal: NotSpacing.sm,
            vertical: NotSpacing.md,
          ),
          child: Row(
            children: [
              Icon(icon, size: NotIconSize.md, color: foreground),
              const SizedBox(width: NotSpacing.md),
              Expanded(
                child: Text(
                  label,
                  style: context.textTheme.bodyLarge?.copyWith(
                    color: foreground,
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
