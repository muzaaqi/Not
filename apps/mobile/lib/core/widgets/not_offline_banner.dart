import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:material_ui/material_ui.dart';

import '../strings/app_strings.dart';
import '../sync/sync_providers.dart';
import '../sync/sync_status.dart';
import '../theme/theme.dart';
import 'not_button.dart';

class NotOfflineBanner extends StatelessWidget {
  const NotOfflineBanner({
    super.key,
    required this.status,
    this.title,
    this.onRetry,
  });

  final SyncStatus status;
  final String? title;
  final VoidCallback? onRetry;

  @override
  Widget build(BuildContext context) {
    final hasFailedOps = status.failedCount > 0;
    final isOffline = !status.isOnline;
    final hasConflict = status.conflictCount > 0;
    final hasLastError = status.lastError != null;
    final hasPending = status.pendingCount > 0;

    if (!hasFailedOps &&
        !isOffline &&
        !hasConflict &&
        !hasLastError &&
        !hasPending) {
      return const SizedBox.shrink();
    }

    final scheme = context.colorScheme;
    final notColors = context.notColors;
    final textTheme = context.textTheme;

    final (background, foreground, icon, message, showRetry) = hasFailedOps
        ? (
            scheme.errorContainer,
            scheme.onErrorContainer,
            LucideIcons.circleAlert,
            '${AppStrings.syncFailedBanner} (${status.failedCount})',
            true,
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
        : hasConflict
        ? (
            notColors.warningSoft,
            notColors.warningSoftForeground,
            LucideIcons.triangleAlert,
            AppStrings.conflictUpdatedElsewhere,
            false,
          )
        : hasLastError
        ? (
            scheme.errorContainer,
            scheme.onErrorContainer,
            LucideIcons.circleAlert,
            status.lastError!,
            true,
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
          horizontal: NotSpacing.lg,
          vertical: NotSpacing.md,
        ),
        decoration: BoxDecoration(
          color: background,
          borderRadius: BorderRadius.circular(NotRadius.xl2),
          border: Border.all(
            color: foreground.withValues(alpha: 0.12),
            width: NotBorder.width,
          ),
        ),
        child: Row(
          children: [
            Icon(icon, size: NotIconSize.md, color: foreground),
            const SizedBox(width: NotSpacing.sm),
            Expanded(
              child: title != null
                  ? Column(
                      mainAxisSize: MainAxisSize.min,
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          title!,
                          style: textTheme.labelLarge?.copyWith(
                            color: foreground,
                          ),
                        ),
                        const SizedBox(height: NotSpacing.xxs),
                        Text(
                          message,
                          style: textTheme.bodySmall?.copyWith(
                            color: foreground.withValues(alpha: 0.9),
                          ),
                        ),
                      ],
                    )
                  : Text(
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
          final engine = ref.read(syncEngineProvider);
          if (status.failedCount > 0) {
            unawaited(engine.retryFailed());
          } else {
            unawaited(engine.syncNow());
          }
        },
      ),
      orElse: () => const SizedBox.shrink(),
    );
  }
}
