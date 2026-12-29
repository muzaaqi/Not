import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:intl/intl.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:material_ui/material_ui.dart';

import '../../../core/api/api_error.dart';
import '../../../core/strings/app_strings.dart';
import '../../../core/theme/theme.dart';
import '../../../core/widgets/widgets.dart';
import '../data/trash_repository.dart';
import '../providers/settings_providers.dart';

class TrashScreen extends ConsumerStatefulWidget {
  const TrashScreen({super.key});

  @override
  ConsumerState<TrashScreen> createState() => _TrashScreenState();
}

class _TrashScreenState extends ConsumerState<TrashScreen> {
  final Set<String> _restoringIds = <String>{};

  Future<void> _restoreItem(TrashItem item) async {
    if (_restoringIds.contains(item.id)) return;
    final confirmed = await showDialog<bool>(
      context: context,
      useRootNavigator: true,
      builder: (dialogContext) {
        return AlertDialog(
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(NotRadius.xl4),
          ),
          title: const Text(AppStrings.trashRestoreConfirmTitle),
          content: const Text(AppStrings.trashRestoreConfirmBody),
          actions: [
            NotButton(
              label: AppStrings.cancel,
              variant: NotButtonVariant.outline,
              onPressed: () => Navigator.of(dialogContext).pop(false),
            ),
            NotButton(
              label: AppStrings.trashRestore,
              onPressed: () => Navigator.of(dialogContext).pop(true),
            ),
          ],
        );
      },
    );
    if (confirmed != true || !mounted) return;
    setState(() => _restoringIds.add(item.id));
    final messenger = ScaffoldMessenger.maybeOf(context);
    try {
      await ref.read(trashRepositoryProvider).restore(item.entityType, item.id);
      ref.invalidate(trashItemsProvider);
      if (messenger != null && messenger.mounted) {
        messenger
          ..hideCurrentSnackBar()
          ..showSnackBar(
            const SnackBar(
              behavior: SnackBarBehavior.floating,
              content: Text(AppStrings.trashRestored),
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
        setState(() => _restoringIds.remove(item.id));
      }
    }
  }

  String _entityLabel(TrashEntityType entityType) {
    return switch (entityType) {
      TrashEntityType.project => AppStrings.projectLabel,
      TrashEntityType.task => AppStrings.quickCaptureTypeTask,
      TrashEntityType.note => AppStrings.quickCaptureTypeNote,
    };
  }

  IconData _entityIcon(TrashEntityType entityType) {
    return switch (entityType) {
      TrashEntityType.project => LucideIcons.folder,
      TrashEntityType.task => LucideIcons.listTodo,
      TrashEntityType.note => LucideIcons.notebookText,
    };
  }

  @override
  Widget build(BuildContext context) {
    final trashAsync = ref.watch(trashItemsProvider);
    final scheme = context.colorScheme;
    final textTheme = context.textTheme;

    return Scaffold(
      appBar: AppBar(title: const Text(AppStrings.trashTitle)),
      body: trashAsync.when(
        loading: () => const Center(child: CircularProgressIndicator()),
        error: (error, _) => NotEmptyState(
          icon: error is NetworkError
              ? LucideIcons.wifiOff
              : LucideIcons.circleAlert,
          mediaVariant: NotEmptyMediaVariant.icon,
          title: AppStrings.errorLoadTrash,
          description: error is ApiError
              ? error.message
              : AppStrings.errorUnknown,
          actionLabel: AppStrings.retry,
          onAction: () => ref.invalidate(trashItemsProvider),
        ),
        data: (items) {
          return RefreshIndicator(
            onRefresh: () async {
              ref.invalidate(trashItemsProvider);
              await ref.read(trashItemsProvider.future);
            },
            child: items.isEmpty
                ? ListView(
                    physics: const AlwaysScrollableScrollPhysics(),
                    children: const [
                      SizedBox(height: NotSpacing.xxxl),
                      NotEmptyState(
                        icon: LucideIcons.trash2,
                        mediaVariant: NotEmptyMediaVariant.icon,
                        title: AppStrings.emptyTrashTitle,
                        description: AppStrings.emptyTrashBody,
                      ),
                    ],
                  )
                : ListView.separated(
                    physics: const AlwaysScrollableScrollPhysics(),
                    padding: EdgeInsets.fromLTRB(
                      NotSpacing.lg,
                      NotSpacing.md,
                      NotSpacing.lg,
                      NotSpacing.xxl + MediaQuery.paddingOf(context).bottom,
                    ),
                    itemCount: items.length,
                    separatorBuilder: (_, _) =>
                        const SizedBox(height: NotSpacing.sm),
                    itemBuilder: (context, index) {
                      final item = items[index];
                      final isRestoring = _restoringIds.contains(item.id);
                      final formattedTime = DateFormat.yMMMd().add_Hm().format(
                        item.deletedAt.toLocal(),
                      );
                      return NotCard(
                        size: NotCardSize.sm,
                        color: scheme.surfaceContainer,
                        borderColor: scheme.outlineVariant.withValues(
                          alpha: 0.6,
                        ),
                        showShadow: false,
                        child: Row(
                          children: [
                            Icon(
                              _entityIcon(item.entityType),
                              size: NotIconSize.md,
                              color: scheme.onSurfaceVariant,
                            ),
                            const SizedBox(width: NotSpacing.md),
                            Expanded(
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Text(
                                    item.title,
                                    maxLines: 1,
                                    overflow: TextOverflow.ellipsis,
                                    style: textTheme.titleSmall,
                                  ),
                                  const SizedBox(height: NotSpacing.xxs),
                                  Text(
                                    '${_entityLabel(item.entityType)} · ${item.projectName} · $formattedTime',
                                    maxLines: 1,
                                    overflow: TextOverflow.ellipsis,
                                    style: textTheme.bodySmall?.copyWith(
                                      color: scheme.onSurfaceVariant,
                                    ),
                                  ),
                                ],
                              ),
                            ),
                            const SizedBox(width: NotSpacing.sm),
                            NotButton(
                              label: AppStrings.trashRestore,
                              icon: LucideIcons.rotateCcw,
                              variant: NotButtonVariant.outline,
                              size: NotButtonSize.sm,
                              isLoading: isRestoring,
                              onPressed: isRestoring
                                  ? null
                                  : () => _restoreItem(item),
                            ),
                          ],
                        ),
                      );
                    },
                  ),
          );
        },
      ),
    );
  }
}
