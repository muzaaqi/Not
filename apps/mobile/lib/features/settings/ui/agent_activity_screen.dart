import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:intl/intl.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:material_ui/material_ui.dart';

import '../../../core/api/api_error.dart';
import '../../../core/strings/app_strings.dart';
import '../../../core/theme/theme.dart';
import '../../../core/widgets/widgets.dart';
import '../data/agent_activity_model.dart';
import '../providers/settings_providers.dart';

String _formatActionLabel(AgentActivityAction action) {
  return switch (action) {
    AgentActivityAction.createProject => AppStrings.agentActionCreateProject,
    AgentActivityAction.updateProject => AppStrings.agentActionUpdateProject,
    AgentActivityAction.deleteProject => AppStrings.agentActionDeleteProject,
    AgentActivityAction.createTask => AppStrings.agentActionCreateTask,
    AgentActivityAction.updateTask => AppStrings.agentActionUpdateTask,
    AgentActivityAction.moveTask => AppStrings.agentActionMoveTask,
    AgentActivityAction.duplicateTask => AppStrings.agentActionDuplicateTask,
    AgentActivityAction.reorderTasks => AppStrings.agentActionReorderTasks,
    AgentActivityAction.deleteTask => AppStrings.agentActionDeleteTask,
    AgentActivityAction.createNote => AppStrings.agentActionCreateNote,
    AgentActivityAction.updateNote => AppStrings.agentActionUpdateNote,
    AgentActivityAction.appendToNote => AppStrings.agentActionAppendNote,
    AgentActivityAction.moveNote => AppStrings.agentActionMoveNote,
    AgentActivityAction.restoreNoteRevision =>
      AppStrings.agentActionRestoreNoteRevision,
    AgentActivityAction.deleteNote => AppStrings.agentActionDeleteNote,
    AgentActivityAction.linkTaskNote => AppStrings.agentActionLinkTaskNote,
    AgentActivityAction.unlinkTaskNote => AppStrings.agentActionUnlinkTaskNote,
    AgentActivityAction.unknown => AppStrings.agentLabel,
  };
}

String? _extractSummaryTitle(AgentActivityItem item) {
  final afterTitle = item.afterSnapshot?['title'];
  if (afterTitle is String && afterTitle.trim().isNotEmpty) {
    return afterTitle.trim();
  }
  final beforeTitle = item.beforeSnapshot?['title'];
  if (beforeTitle is String && beforeTitle.trim().isNotEmpty) {
    return beforeTitle.trim();
  }
  return null;
}

class AgentActivityScreen extends ConsumerStatefulWidget {
  const AgentActivityScreen({super.key});

  @override
  ConsumerState<AgentActivityScreen> createState() =>
      _AgentActivityScreenState();
}

class _AgentActivityScreenState extends ConsumerState<AgentActivityScreen> {
  final Set<String> _revertingIds = <String>{};

  Future<void> _confirmRevert(AgentActivityItem item) async {
    if (_revertingIds.contains(item.id)) {
      return;
    }
    final confirmed = await showDialog<bool>(
      context: context,
      useRootNavigator: true,
      builder: (dialogContext) {
        return AlertDialog(
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(NotRadius.xl4),
          ),
          title: const Text(AppStrings.agentActivityRevertConfirmTitle),
          content: const Text(AppStrings.agentActivityRevertConfirmBody),
          actions: [
            NotButton(
              label: AppStrings.cancel,
              variant: NotButtonVariant.outline,
              onPressed: () => Navigator.of(dialogContext).pop(false),
            ),
            NotButton(
              label: AppStrings.agentActivityRevert,
              variant: NotButtonVariant.destructive,
              onPressed: () => Navigator.of(dialogContext).pop(true),
            ),
          ],
        );
      },
    );
    if (confirmed != true || !mounted) {
      return;
    }

    setState(() => _revertingIds.add(item.id));
    final messenger = ScaffoldMessenger.maybeOf(context);
    try {
      await ref.read(agentActivityControllerProvider.notifier).revert(item.id);
      if (messenger != null && messenger.mounted) {
        messenger
          ..hideCurrentSnackBar()
          ..showSnackBar(
            const SnackBar(
              behavior: SnackBarBehavior.floating,
              content: Text(AppStrings.agentActivityRevertSuccess),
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
        setState(() => _revertingIds.remove(item.id));
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final activityAsync = ref.watch(agentActivityProvider);

    return Scaffold(
      appBar: AppBar(title: const Text(AppStrings.agentActivityTitle)),
      body: activityAsync.when(
        loading: () => const Center(child: CircularProgressIndicator()),
        error: (error, _) => NotEmptyState(
          icon: error is NetworkError
              ? LucideIcons.wifiOff
              : LucideIcons.circleAlert,
          mediaVariant: NotEmptyMediaVariant.icon,
          title: AppStrings.errorLoadAgentActivity,
          description: error is ApiError
              ? error.message
              : AppStrings.errorUnknown,
          actionLabel: AppStrings.retry,
          onAction: () => ref.invalidate(agentActivityProvider),
        ),
        data: (items) {
          return RefreshIndicator(
            onRefresh: () async {
              ref.invalidate(agentActivityProvider);
              await ref.read(agentActivityProvider.future);
            },
            child: items.isEmpty
                ? ListView(
                    physics: const AlwaysScrollableScrollPhysics(),
                    children: const [
                      SizedBox(height: NotSpacing.xxxl),
                      NotEmptyState(
                        icon: LucideIcons.history,
                        mediaVariant: NotEmptyMediaVariant.icon,
                        title: AppStrings.emptyAgentActivityTitle,
                        description: AppStrings.emptyAgentActivityBody,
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
                        const SizedBox(height: NotSpacing.md),
                    itemBuilder: (context, index) {
                      final item = items[index];
                      return _AgentActivityCard(
                        item: item,
                        isReverting: _revertingIds.contains(item.id),
                        onRevert: item.isReverted
                            ? null
                            : () => _confirmRevert(item),
                      );
                    },
                  ),
          );
        },
      ),
    );
  }
}

class _AgentActivityCard extends StatelessWidget {
  const _AgentActivityCard({
    required this.item,
    required this.isReverting,
    this.onRevert,
  });

  final AgentActivityItem item;
  final bool isReverting;
  final VoidCallback? onRevert;

  @override
  Widget build(BuildContext context) {
    final scheme = context.colorScheme;
    final textTheme = context.textTheme;
    final summaryTitle = _extractSummaryTitle(item);
    final formattedTime = DateFormat.yMMMd().add_Hm().format(
      item.createdAt.toLocal(),
    );

    final notColors = context.notColors;
    final keyLabel = item.apiKeyLabel?.trim();

    return NotCard(
      size: NotCardSize.sm,
      color: scheme.surfaceContainer,
      borderColor: scheme.outlineVariant.withValues(alpha: 0.6),
      showShadow: false,
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Icon(
            LucideIcons.bot,
            size: NotIconSize.md,
            color: item.isReverted ? scheme.onSurfaceVariant : notColors.agent,
          ),
          const SizedBox(width: NotSpacing.md),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  _formatActionLabel(item.action),
                  style: textTheme.titleSmall,
                ),
                if (summaryTitle != null) ...[
                  const SizedBox(height: NotSpacing.xxs),
                  Text(
                    summaryTitle,
                    maxLines: 2,
                    overflow: TextOverflow.ellipsis,
                    style: textTheme.bodySmall?.copyWith(
                      color: scheme.onSurfaceVariant,
                    ),
                  ),
                ],
                const SizedBox(height: NotSpacing.xs),
                Wrap(
                  spacing: NotSpacing.xs,
                  runSpacing: NotSpacing.xs,
                  crossAxisAlignment: WrapCrossAlignment.center,
                  children: [
                    Text(
                      keyLabel != null && keyLabel.isNotEmpty
                          ? '$keyLabel · $formattedTime'
                          : formattedTime,
                      style: textTheme.bodySmall?.copyWith(
                        color: scheme.onSurfaceVariant,
                      ),
                    ),
                    if (item.isReverted)
                      const NotBadge(
                        label: AppStrings.agentActivityReverted,
                        icon: LucideIcons.rotateCcw,
                        variant: NotBadgeVariant.outline,
                      ),
                  ],
                ),
              ],
            ),
          ),
          if (onRevert != null) ...[
            const SizedBox(width: NotSpacing.sm),
            NotButton(
              label: AppStrings.agentActivityRevert,
              icon: LucideIcons.rotateCcw,
              variant: NotButtonVariant.outline,
              size: NotButtonSize.sm,
              isLoading: isReverting,
              onPressed: isReverting ? null : onRevert,
            ),
          ],
        ],
      ),
    );
  }
}
