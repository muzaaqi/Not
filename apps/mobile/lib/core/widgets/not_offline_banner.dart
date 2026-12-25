import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:material_ui/material_ui.dart';

import '../strings/app_strings.dart';
import '../sync/sync_providers.dart';
import '../sync/sync_status.dart';
import '../theme/theme.dart';
import 'not_button.dart';

class NotOfflineBanner extends StatelessWidget {
  const NotOfflineBanner({super.key, required this.status, this.onRetry});

  final SyncStatus status;
  final VoidCallback? onRetry;

  @override
  Widget build(BuildContext context) {
    final hasFailure = status.failedCount > 0 || status.lastError != null;
    final hasConflict = status.conflictCount > 0;
    final isOffline = !status.isOnline;
    final hasPending = status.pendingCount > 0;

    if (!hasFailure && !hasConflict && !isOffline && !hasPending) {
      return const SizedBox.shrink();
    }

    final scheme = context.colorScheme;
    final notColors = context.notColors;
    final textTheme = context.textTheme;

    final (background, foreground, icon, message, showRetry) = hasFailure
        ? (
            scheme.errorContainer,
            scheme.onErrorContainer,
            LucideIcons.circleAlert,
            status.failedCount > 0
                ? '${AppStrings.syncFailedBanner} (${status.failedCount})'
                : AppStrings.syncFailedBanner,
            true,
          )
        : hasConflict
        ? (
            notColors.warningSoft,
            notColors.warningSoftForeground,
            LucideIcons.triangleAlert,
            AppStrings.conflictUpdatedElsewhere,
            false,
          )
        : isOffline
        ? (
            notColors.warningSoft,
            notColors.warningSoftForeground,
            LucideIcons.wifiOff,
            hasPending
                ? '${AppStrings.offlineBanner} (${status.pendingCount} ${AppStrings.pendingChangesLabel.toLowerCase()})'
                : AppStrings.offlineBanner,
            false,
          )
        : (
            notColors.primarySoft,
            notColors.primarySoftForeground,
            LucideIcons.cloudUpload,
            '${status.pendingCount} ${AppStrings.pendingChangesLabel}',
            false,
          );

    return Semantics(
      liveRegion: true,
      child: Container(
        width: double.infinity,
        padding: const EdgeInsets.symmetric(
          horizontal: NotSpacing.md,
          vertical: NotSpacing.sm,
        ),
        decoration: BoxDecoration(
          color: background,
          borderRadius: BorderRadius.circular(NotRadius.base),
          border: Border.all(color: foreground.withValues(alpha: 0.2)),
        ),
        child: Row(
          children: [
            Icon(icon, size: 18, color: foreground),
            const SizedBox(width: NotSpacing.sm),
            Expanded(
              child: Text(
                message,
                style: textTheme.labelMedium?.copyWith(color: foreground),
              ),
            ),
            if (showRetry && onRetry != null) ...[
              const SizedBox(width: NotSpacing.sm),
              NotButton(
                label: AppStrings.retry,
                variant: NotButtonVariant.ghost,
                onPressed: onRetry,
              ),
            ],
          ],
        ),
      ),
    );
  }
}

class NotSyncStatusBanner extends ConsumerWidget {
  const NotSyncStatusBanner({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final statusAsync = ref.watch(syncStatusProvider);
    return statusAsync.maybeWhen(
      data: (status) => NotOfflineBanner(
        status: status,
        onRetry: () {
          ref.read(syncEngineProvider).retryFailed();
        },
      ),
      orElse: () => const SizedBox.shrink(),
    );
  }
}
