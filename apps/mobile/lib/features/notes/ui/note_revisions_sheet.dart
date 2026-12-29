import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:intl/intl.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:material_ui/material_ui.dart';

import '../../../core/api/api_error.dart';
import '../../../core/api/api_providers.dart';
import '../../../core/strings/app_strings.dart';
import '../../../core/theme/theme.dart';
import '../../../core/widgets/widgets.dart';
import '../data/note_revisions_repository.dart';

final noteRevisionsRepositoryProvider = Provider<NoteRevisionsRepository>((
  ref,
) {
  return NoteRevisionsRepository(dio: ref.watch(dioProvider));
});

final noteRevisionsProvider = FutureProvider.autoDispose
    .family<List<NoteRevisionSummary>, String>((ref, noteId) {
      return ref.watch(noteRevisionsRepositoryProvider).list(noteId);
    });

Future<bool?> showNoteRevisionsSheet(
  BuildContext context, {
  required String noteId,
  required int currentVersion,
}) {
  return showNotBottomSheet<bool>(
    context: context,
    title: AppStrings.noteRevisionsTitle,
    builder: (sheetContext) =>
        _NoteRevisionsSheetBody(noteId: noteId, currentVersion: currentVersion),
  );
}

class _NoteRevisionsSheetBody extends ConsumerStatefulWidget {
  const _NoteRevisionsSheetBody({
    required this.noteId,
    required this.currentVersion,
  });

  final String noteId;
  final int currentVersion;

  @override
  ConsumerState<_NoteRevisionsSheetBody> createState() =>
      _NoteRevisionsSheetBodyState();
}

class _NoteRevisionsSheetBodyState
    extends ConsumerState<_NoteRevisionsSheetBody> {
  String? _restoringId;

  Future<void> _restore(NoteRevisionSummary revision) async {
    if (_restoringId != null) return;
    setState(() => _restoringId = revision.id);
    final messenger = ScaffoldMessenger.maybeOf(context);
    try {
      await ref
          .read(noteRevisionsRepositoryProvider)
          .restore(
            noteId: widget.noteId,
            revisionId: revision.id,
            expectedVersion: widget.currentVersion,
          );
      if (mounted) {
        Navigator.of(context).pop(true);
      }
      if (messenger != null && messenger.mounted) {
        messenger
          ..hideCurrentSnackBar()
          ..showSnackBar(
            const SnackBar(
              behavior: SnackBarBehavior.floating,
              content: Text(AppStrings.noteRevisionRestored),
            ),
          );
      }
    } on ApiError catch (error) {
      if (messenger != null && messenger.mounted) {
        messenger
          ..hideCurrentSnackBar()
          ..showSnackBar(
            SnackBar(
              behavior: SnackBarBehavior.floating,
              content: Text(error.message),
            ),
          );
      }
    } on Object {
      if (messenger != null && messenger.mounted) {
        messenger
          ..hideCurrentSnackBar()
          ..showSnackBar(
            const SnackBar(
              behavior: SnackBarBehavior.floating,
              content: Text(AppStrings.errorUnknown),
            ),
          );
      }
    } finally {
      if (mounted) {
        setState(() => _restoringId = null);
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final revisionsAsync = ref.watch(noteRevisionsProvider(widget.noteId));
    final scheme = context.colorScheme;
    final textTheme = context.textTheme;

    return revisionsAsync.when(
      loading: () => const Padding(
        padding: EdgeInsets.symmetric(vertical: NotSpacing.xl),
        child: Center(child: CircularProgressIndicator()),
      ),
      error: (error, _) => NotEmptyState(
        icon: LucideIcons.circleAlert,
        mediaVariant: NotEmptyMediaVariant.icon,
        title: AppStrings.errorLoadRevisions,
        description: error is ApiError
            ? error.message
            : AppStrings.errorUnknown,
        actionLabel: AppStrings.retry,
        onAction: () => ref.invalidate(noteRevisionsProvider(widget.noteId)),
      ),
      data: (revisions) {
        if (revisions.isEmpty) {
          return const NotEmptyState(
            icon: LucideIcons.history,
            mediaVariant: NotEmptyMediaVariant.icon,
            title: AppStrings.emptyRevisionsTitle,
            description: AppStrings.emptyRevisionsBody,
          );
        }
        return Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            for (var index = 0; index < revisions.length; index += 1) ...[
              if (index > 0) const SizedBox(height: NotSpacing.sm),
              NotCard(
                size: NotCardSize.sm,
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      children: [
                        NotBadge(
                          label: 'v${revisions[index].revisionNumber}',
                          variant: NotBadgeVariant.neutral,
                        ),
                        const SizedBox(width: NotSpacing.xs),
                        if (revisions[index].createdBy == 'agent')
                          NotBadge(
                            label:
                                revisions[index].createdByLabel ??
                                AppStrings.agentLabel,
                            icon: LucideIcons.bot,
                            variant: NotBadgeVariant.agent,
                          ),
                        const Spacer(),
                        Text(
                          DateFormat.MMMd().add_Hm().format(
                            revisions[index].createdAt.toLocal(),
                          ),
                          style: textTheme.bodySmall?.copyWith(
                            color: scheme.onSurfaceVariant,
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: NotSpacing.xs),
                    Text(revisions[index].title, style: textTheme.titleSmall),
                    if (revisions[index].bodyPreview.trim().isNotEmpty) ...[
                      const SizedBox(height: NotSpacing.xxs),
                      Text(
                        revisions[index].bodyPreview.trim(),
                        maxLines: 2,
                        overflow: TextOverflow.ellipsis,
                        style: textTheme.bodySmall?.copyWith(
                          color: scheme.onSurfaceVariant,
                        ),
                      ),
                    ],
                    const SizedBox(height: NotSpacing.sm),
                    NotButton(
                      label: AppStrings.noteRevisionRestore,
                      icon: LucideIcons.rotateCcw,
                      variant: NotButtonVariant.outline,
                      size: NotButtonSize.sm,
                      isLoading: _restoringId == revisions[index].id,
                      onPressed: _restoringId != null
                          ? null
                          : () => _restore(revisions[index]),
                    ),
                  ],
                ),
              ),
            ],
          ],
        );
      },
    );
  }
}
