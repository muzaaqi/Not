import 'dart:async';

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
  final hostMessenger = ScaffoldMessenger.maybeOf(context);
  final hostNavigator = Navigator.maybeOf(context, rootNavigator: true);

  return showNotBottomSheet<void>(
    context: context,
    title: project.name,
    builder: (sheetContext) {
      return _ProjectActionsSheetBody(
        project: project,
        hostMessenger: hostMessenger,
        hostNavigator: hostNavigator,
      );
    },
  );
}

class _ProjectActionsSheetBody extends ConsumerWidget {
  const _ProjectActionsSheetBody({
    required this.project,
    this.hostMessenger,
    this.hostNavigator,
  });

  final Project project;
  final ScaffoldMessengerState? hostMessenger;
  final NavigatorState? hostNavigator;

  void _showError() {
    if (hostMessenger != null && hostMessenger!.mounted) {
      hostMessenger!
        ..hideCurrentSnackBar()
        ..showSnackBar(const SnackBar(content: Text(AppStrings.errorUnknown)));
    }
  }

  Future<void> _togglePin(BuildContext context, WidgetRef ref) async {
    final controller = ref.read(projectsControllerProvider.notifier);
    final shouldPin = project.pinnedAt == null;
    Navigator.of(context).pop();
    try {
      await controller.updateProject(projectId: project.id, pinned: shouldPin);
    } on Object {
      _showError();
    }
  }

  Future<void> _openRename(BuildContext context) async {
    final navigatorContext = hostNavigator?.context;
    Navigator.of(context).pop();
    if (navigatorContext == null || !navigatorContext.mounted) {
      return;
    }
    await showRenameProjectSheet(navigatorContext, project: project);
  }

  Future<void> _toggleArchive(BuildContext context, WidgetRef ref) async {
    final controller = ref.read(projectsControllerProvider.notifier);
    final shouldArchive = project.archivedAt == null;
    Navigator.of(context).pop();
    try {
      await controller.updateProject(
        projectId: project.id,
        archived: shouldArchive,
      );
    } on Object {
      _showError();
      return;
    }
    if (hostMessenger == null || !hostMessenger!.mounted) {
      return;
    }
    hostMessenger!
      ..hideCurrentSnackBar()
      ..showSnackBar(
        SnackBar(
          behavior: SnackBarBehavior.floating,
          duration: NotDuration.toast,
          content: Text(
            shouldArchive
                ? AppStrings.projectArchived
                : AppStrings.projectUnarchived,
          ),
          action: SnackBarAction(
            label: AppStrings.undo,
            onPressed: () {
              unawaited(
                controller
                    .updateProject(
                      projectId: project.id,
                      archived: !shouldArchive,
                    )
                    .catchError((Object _) => _showError()),
              );
            },
          ),
        ),
      );
  }

  Future<void> _confirmDelete(BuildContext context, WidgetRef ref) async {
    final controller = ref.read(projectsControllerProvider.notifier);
    final navigatorContext = hostNavigator?.context;
    Navigator.of(context).pop();
    if (navigatorContext == null || !navigatorContext.mounted) {
      return;
    }
    final confirmed = await showDialog<bool>(
      context: navigatorContext,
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
    try {
      await controller.deleteProject(project.id);
    } on Object {
      _showError();
      return;
    }
    if (hostMessenger != null && hostMessenger!.mounted) {
      hostMessenger!
        ..hideCurrentSnackBar()
        ..showSnackBar(
          const SnackBar(content: Text(AppStrings.projectDeleted)),
        );
    }
  }

  Future<void> _updateColor(
    BuildContext context,
    WidgetRef ref,
    NotCardColor? color,
  ) async {
    final controller = ref.read(projectsControllerProvider.notifier);
    Navigator.of(context).pop();
    try {
      await controller.updateProject(
        projectId: project.id,
        color: color,
        clearColor: color == null && project.color != null,
      );
    } on Object {
      _showError();
    }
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
        if (!isArchived) ...[
          Padding(
            padding: const EdgeInsets.symmetric(
              horizontal: NotSpacing.sm,
              vertical: NotSpacing.xs,
            ),
            child: NotColorSwatchPicker(
              selectedColor: project.color,
              onSelected: (color) => _updateColor(context, ref, color),
            ),
          ),
          const SizedBox(height: NotSpacing.xs),
          _ActionRow(
            icon: isPinned ? LucideIcons.pinOff : LucideIcons.pin,
            label: isPinned ? AppStrings.unpin : AppStrings.pin,
            onTap: () => _togglePin(context, ref),
          ),
          _ActionRow(
            icon: LucideIcons.pencil,
            label: AppStrings.renameProject,
            onTap: () => _openRename(context),
          ),
        ],
        if (!project.isInbox) ...[
          _ActionRow(
            icon: isArchived ? LucideIcons.archiveRestore : LucideIcons.archive,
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
