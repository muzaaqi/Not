import 'dart:async';
import 'dart:io';

import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:material_ui/material_ui.dart';
import 'package:path_provider/path_provider.dart';

import '../../../core/platform/native_share_service.dart';
import '../../../core/strings/app_strings.dart';
import '../../../core/theme/theme.dart';
import '../../../core/widgets/widgets.dart';
import '../../projects/data/project_model.dart';
import '../../projects/providers/projects_providers.dart';
import '../data/note_model.dart';
import '../providers/notes_providers.dart';

Future<String> _defaultExportMarkdown(String filename, String content) async {
  final directory = await getApplicationDocumentsDirectory();
  final file = File('${directory.path}/$filename');
  await file.writeAsString(content);
  return file.path;
}

String _sanitizeFilename(String title) {
  final cleaned = title
      .trim()
      .toLowerCase()
      .replaceAll(RegExp(r'[^a-z0-9]+'), '-')
      .replaceAll(RegExp(r'^-+|-+$'), '');
  final base = cleaned.isEmpty ? 'note' : cleaned;
  return '$base.md';
}

Future<bool> confirmAndDeleteNote(
  BuildContext context, {
  required NoteSummary note,
  VoidCallback? onDeleted,
}) async {
  final messenger = ScaffoldMessenger.maybeOf(context);
  final container = ProviderScope.containerOf(context, listen: false);
  final controller = container.read(notesControllerProvider.notifier);
  final confirmed = await showDialog<bool>(
    context: context,
    useRootNavigator: true,
    builder: (dialogContext) {
      return AlertDialog(
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(NotRadius.xl4),
        ),
        title: const Text(AppStrings.deleteNoteConfirmTitle),
        content: const Text(AppStrings.deleteNoteConfirmBody),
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
    return false;
  }
  await controller.deleteNote(note.id);
  onDeleted?.call();
  if (messenger != null && messenger.mounted) {
    messenger
      ..hideCurrentSnackBar()
      ..showSnackBar(
        const SnackBar(
          behavior: SnackBarBehavior.floating,
          duration: NotDuration.toast,
          content: Text(AppStrings.noteDeleted),
        ),
      );
  }
  return true;
}

Future<void> showNoteActionsSheet(
  BuildContext context, {
  required NoteSummary note,
  String? fullMarkdown,
  bool isReadOnly = false,
  VoidCallback? onDeleted,
  Future<String> Function(String filename, String content)? exportMarkdownFile,
}) {
  final messenger = ScaffoldMessenger.maybeOf(context);
  final container = ProviderScope.containerOf(context, listen: false);
  final controller = container.read(notesControllerProvider.notifier);

  Future<String?> resolveFullMarkdown() async {
    if (fullMarkdown != null) {
      return fullMarkdown;
    }
    try {
      final fetched = await controller.fetchNoteDetail(note.id);
      if (fetched == null || !fetched.isBodyLoaded) {
        return null;
      }
      return fetched.bodyMarkdown;
    } on Object {
      return null;
    }
  }

  return showNotBottomSheet<void>(
    context: context,
    builder: (sheetContext) {
      final scheme = sheetContext.colorScheme;
      final textTheme = sheetContext.textTheme;
      final projects =
          container.read(projectsStreamProvider(includeArchived: true)).value ??
          const <Project>[];
      final targetProjects = projects
          .where(
            (project) =>
                project.archivedAt == null && project.id != note.projectId,
          )
          .toList();

      return Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text(
            note.title.isEmpty ? AppStrings.untitledNote : note.title,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: textTheme.headlineSmall,
          ),
          const SizedBox(height: NotSpacing.sm),
          if (!isReadOnly) ...[
            Padding(
              padding: const EdgeInsets.symmetric(
                horizontal: NotSpacing.sm,
                vertical: NotSpacing.xs,
              ),
              child: NotColorSwatchPicker(
                selectedColor: note.color,
                onSelected: (color) async {
                  Navigator.of(sheetContext).pop();
                  try {
                    await controller.updateNote(
                      noteId: note.id,
                      color: color,
                      clearColor: color == null && note.color != null,
                    );
                  } on Object {
                    if (messenger != null && messenger.mounted) {
                      messenger
                        ..hideCurrentSnackBar()
                        ..showSnackBar(
                          const SnackBar(
                            behavior: SnackBarBehavior.floating,
                            duration: NotDuration.toast,
                            content: Text(AppStrings.errorUnknown),
                          ),
                        );
                    }
                  }
                },
              ),
            ),
            const SizedBox(height: NotSpacing.xs),
            ListTile(
              minTileHeight: NotSizes.minTouchTarget,
              leading: Icon(
                note.isContext ? LucideIcons.bookX : LucideIcons.bookOpen,
                size: NotIconSize.md,
              ),
              title: Text(
                note.isContext
                    ? AppStrings.removeProjectContext
                    : AppStrings.setAsProjectContext,
              ),
              onTap: () async {
                Navigator.of(sheetContext).pop();
                await controller.updateNote(
                  noteId: note.id,
                  isContext: !note.isContext,
                );
              },
            ),
            ListTile(
              minTileHeight: NotSizes.minTouchTarget,
              leading: Icon(
                note.pinnedAt != null ? LucideIcons.pinOff : LucideIcons.pin,
                size: NotIconSize.md,
              ),
              title: Text(
                note.pinnedAt != null ? AppStrings.unpin : AppStrings.pin,
              ),
              onTap: () async {
                Navigator.of(sheetContext).pop();
                await controller.updateNote(
                  noteId: note.id,
                  pinned: note.pinnedAt == null,
                );
              },
            ),
            ListTile(
              minTileHeight: NotSizes.minTouchTarget,
              leading: const Icon(
                LucideIcons.folderInput,
                size: NotIconSize.md,
              ),
              title: const Text(AppStrings.moveToProject),
              onTap: () async {
                Navigator.of(sheetContext).pop();
                if (targetProjects.isEmpty) {
                  if (messenger != null && messenger.mounted) {
                    messenger
                      ..hideCurrentSnackBar()
                      ..showSnackBar(
                        const SnackBar(
                          content: Text(AppStrings.noOtherProjects),
                        ),
                      );
                  }
                  return;
                }
                final selectedProjectId = await showNotBottomSheet<String>(
                  context: context,
                  builder: (pickerContext) {
                    return Column(
                      mainAxisSize: MainAxisSize.min,
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        Text(
                          AppStrings.moveToProject,
                          style: pickerContext.textTheme.headlineSmall,
                        ),
                        const SizedBox(height: NotSpacing.xs),
                        Text(
                          AppStrings.moveNoteClearsLinksWarning,
                          style: pickerContext.textTheme.bodySmall?.copyWith(
                            color: pickerContext.colorScheme.onSurfaceVariant,
                          ),
                        ),
                        const SizedBox(height: NotSpacing.sm),
                        for (final project in targetProjects)
                          ListTile(
                            minTileHeight: NotSizes.minTouchTarget,
                            leading: const Icon(
                              LucideIcons.folder,
                              size: NotIconSize.md,
                            ),
                            title: Text(project.name),
                            onTap: () =>
                                Navigator.of(pickerContext).pop(project.id),
                          ),
                      ],
                    );
                  },
                );
                if (selectedProjectId == null) {
                  return;
                }
                final previousProjectId = note.projectId;
                final previousLinkedTaskIds =
                    container
                        .read(noteLinksProvider(note.id))
                        .value
                        ?.map((link) => link.taskId)
                        .toList() ??
                    const <String>[];
                await controller.moveNote(
                  noteId: note.id,
                  targetProjectId: selectedProjectId,
                );
                if (messenger == null || !messenger.mounted) {
                  return;
                }
                messenger
                  ..hideCurrentSnackBar()
                  ..showSnackBar(
                    SnackBar(
                      behavior: SnackBarBehavior.floating,
                      duration: NotDuration.toast,
                      content: const Text(AppStrings.noteMoved),
                      action: SnackBarAction(
                        label: AppStrings.undo,
                        onPressed: () {
                          unawaited(
                            controller
                                .moveNote(
                                  noteId: note.id,
                                  targetProjectId: previousProjectId,
                                )
                                .then((_) async {
                                  for (final taskId in previousLinkedTaskIds) {
                                    await controller.linkTaskAndNote(
                                      taskId: taskId,
                                      noteId: note.id,
                                    );
                                  }
                                })
                                .catchError((Object _) {}),
                          );
                        },
                      ),
                    ),
                  );
              },
            ),
          ],
          ListTile(
            minTileHeight: NotSizes.minTouchTarget,
            leading: const Icon(LucideIcons.share2, size: NotIconSize.md),
            title: const Text(AppStrings.shareAsText),
            onTap: () async {
              Navigator.of(sheetContext).pop();
              final content = await resolveFullMarkdown();
              if (content == null) {
                return;
              }
              final header = note.title.trim().isEmpty
                  ? ''
                  : '${note.title.trim()}\n\n';
              await NativeShareService.sharePlainText(
                text: '$header$content',
                subject: note.title.trim().isEmpty ? null : note.title.trim(),
              );
            },
          ),
          ListTile(
            minTileHeight: NotSizes.minTouchTarget,
            leading: const Icon(LucideIcons.copy, size: NotIconSize.md),
            title: const Text(AppStrings.copyMarkdown),
            onTap: () async {
              Navigator.of(sheetContext).pop();
              final content = await resolveFullMarkdown();
              if (content == null) {
                if (messenger != null && messenger.mounted) {
                  messenger
                    ..hideCurrentSnackBar()
                    ..showSnackBar(
                      const SnackBar(content: Text(AppStrings.errorUnknown)),
                    );
                }
                return;
              }
              await Clipboard.setData(ClipboardData(text: content));
              if (messenger != null && messenger.mounted) {
                messenger
                  ..hideCurrentSnackBar()
                  ..showSnackBar(
                    const SnackBar(
                      behavior: SnackBarBehavior.floating,
                      duration: NotDuration.toast,
                      content: Text(AppStrings.markdownCopied),
                    ),
                  );
              }
            },
          ),
          ListTile(
            minTileHeight: NotSizes.minTouchTarget,
            leading: const Icon(LucideIcons.download, size: NotIconSize.md),
            title: const Text(AppStrings.exportMarkdown),
            onTap: () async {
              Navigator.of(sheetContext).pop();
              final content = await resolveFullMarkdown();
              if (content == null) {
                if (messenger != null && messenger.mounted) {
                  messenger
                    ..hideCurrentSnackBar()
                    ..showSnackBar(
                      const SnackBar(content: Text(AppStrings.errorUnknown)),
                    );
                }
                return;
              }
              final exporter = exportMarkdownFile ?? _defaultExportMarkdown;
              try {
                final filename = _sanitizeFilename(note.title);
                await exporter(filename, content);
                if (messenger != null && messenger.mounted) {
                  messenger
                    ..hideCurrentSnackBar()
                    ..showSnackBar(
                      const SnackBar(
                        behavior: SnackBarBehavior.floating,
                        duration: NotDuration.toast,
                        content: Text(AppStrings.markdownExported),
                      ),
                    );
                }
              } on Object {
                if (messenger != null && messenger.mounted) {
                  messenger
                    ..hideCurrentSnackBar()
                    ..showSnackBar(
                      const SnackBar(content: Text(AppStrings.errorUnknown)),
                    );
                }
              }
            },
          ),
          if (!isReadOnly)
            ListTile(
              minTileHeight: NotSizes.minTouchTarget,
              leading: Icon(
                LucideIcons.trash2,
                size: NotIconSize.md,
                color: scheme.error,
              ),
              title: Text(
                AppStrings.delete,
                style: textTheme.bodyLarge?.copyWith(color: scheme.error),
              ),
              onTap: () async {
                Navigator.of(sheetContext).pop();
                await confirmAndDeleteNote(
                  context,
                  note: note,
                  onDeleted: onDeleted,
                );
              },
            ),
        ],
      );
    },
  );
}
