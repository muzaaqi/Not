import 'package:flutter_markdown_plus/flutter_markdown_plus.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:material_ui/material_ui.dart';

import '../../../core/settings/code_ligatures_provider.dart';
import '../../../core/strings/app_strings.dart';
import '../../../core/theme/theme.dart';
import '../../../core/widgets/widgets.dart';
import '../data/app_update_model.dart';
import '../providers/app_update_providers.dart';

String _normalizeVersionTag(String version) {
  final trimmed = version.trim();
  return trimmed.startsWith('v') ? trimmed : 'v$trimmed';
}

String _formatVersionTransition(String currentVersion, String nextTag) {
  return '${_normalizeVersionTag(currentVersion)} → ${_normalizeVersionTag(nextTag)}';
}

Future<void> showAppUpdateSheet(BuildContext context) {
  return showNotBottomSheet<void>(
    context: context,
    title: AppStrings.updateAvailableTitle,
    builder: (sheetContext) => const AppUpdateSheetBody(),
  );
}

class AppUpdateSheetBody extends ConsumerWidget {
  const AppUpdateSheetBody({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final state = ref.watch(appUpdateControllerProvider);
    final controller = ref.read(appUpdateControllerProvider.notifier);
    final scheme = context.colorScheme;
    final textTheme = context.textTheme;
    final release = state.availableRelease;

    return Padding(
      padding: const EdgeInsets.only(bottom: NotSpacing.md),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          if (release != null) ...[
            Row(
              children: [
                Icon(LucideIcons.download, size: 20, color: scheme.primary),
                const SizedBox(width: NotSpacing.sm),
                Expanded(
                  child: Text(
                    _formatVersionTransition(
                      state.currentVersion,
                      release.tagName,
                    ),
                    style: textTheme.titleMedium?.copyWith(
                      fontWeight: FontWeight.w600,
                      color: scheme.onSurface,
                    ),
                  ),
                ),
              ],
            ),
            if (release.notes.isNotEmpty) ...[
              const SizedBox(height: NotSpacing.md),
              ConstrainedBox(
                constraints: const BoxConstraints(maxHeight: 220),
                child: SingleChildScrollView(
                  child: MarkdownBody(
                    data: release.notes,
                    selectable: false,
                    styleSheet: MarkdownStyleSheet(
                      p: textTheme.bodyMedium?.copyWith(
                        color: scheme.onSurfaceVariant,
                      ),
                      h1: textTheme.titleLarge?.copyWith(
                        color: scheme.onSurface,
                        fontWeight: FontWeight.w600,
                      ),
                      h2: textTheme.titleMedium?.copyWith(
                        color: scheme.onSurface,
                        fontWeight: FontWeight.w600,
                      ),
                      h3: textTheme.titleSmall?.copyWith(
                        color: scheme.onSurface,
                        fontWeight: FontWeight.w600,
                      ),
                      listBullet: textTheme.bodyMedium?.copyWith(
                        color: scheme.onSurfaceVariant,
                      ),
                      strong: textTheme.bodyMedium?.copyWith(
                        color: scheme.onSurface,
                        fontWeight: FontWeight.w600,
                      ),
                      code: NotTypography.monoStyle(
                        textTheme.bodySmall,
                        enableLigatures: ref.watch(
                          codeLigaturesSettingProvider,
                        ),
                        color: scheme.onSurface,
                        backgroundColor: scheme.surfaceContainerHighest,
                      ),
                      blockquote: textTheme.bodyMedium?.copyWith(
                        color: scheme.onSurfaceVariant,
                      ),
                    ),
                    imageBuilder: (_, _, _) => const SizedBox.shrink(),
                    onTapLink: (_, _, _) {},
                  ),
                ),
              ),
            ],
            const SizedBox(height: NotSpacing.lg),
          ],
          switch (state.phase) {
            AppUpdatePhase.downloading => Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                LinearProgressIndicator(
                  value: state.downloadProgress,
                  borderRadius: BorderRadius.circular(NotRadius.full),
                ),
                const SizedBox(height: NotSpacing.sm),
                Text(
                  state.downloadProgress != null
                      ? '${AppStrings.downloadingUpdate} ${(state.downloadProgress! * 100).round()}%'
                      : AppStrings.downloadingUpdate,
                  style: textTheme.bodySmall?.copyWith(
                    color: scheme.onSurfaceVariant,
                  ),
                ),
                const SizedBox(height: NotSpacing.md),
                NotButton(
                  label: AppStrings.cancel,
                  variant: NotButtonVariant.outline,
                  expand: true,
                  onPressed: controller.cancelDownload,
                ),
              ],
            ),
            AppUpdatePhase.installing => Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                const LinearProgressIndicator(),
                const SizedBox(height: NotSpacing.sm),
                Text(
                  AppStrings.installingUpdate,
                  style: textTheme.bodySmall?.copyWith(
                    color: scheme.onSurfaceVariant,
                  ),
                ),
              ],
            ),
            AppUpdatePhase.permissionRequired => Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Text(
                  AppStrings.installPermissionTitle,
                  style: textTheme.titleSmall?.copyWith(
                    fontWeight: FontWeight.w600,
                    color: scheme.onSurface,
                  ),
                ),
                const SizedBox(height: NotSpacing.xs),
                Text(
                  AppStrings.installPermissionBody,
                  style: textTheme.bodyMedium?.copyWith(
                    color: scheme.onSurfaceVariant,
                  ),
                ),
                const SizedBox(height: NotSpacing.md),
                Row(
                  children: [
                    Expanded(
                      child: NotButton(
                        label: AppStrings.openAndroidSettings,
                        variant: NotButtonVariant.outline,
                        expand: true,
                        onPressed: () {
                          controller.openPermissionSettings();
                        },
                      ),
                    ),
                    const SizedBox(width: NotSpacing.sm),
                    Expanded(
                      child: NotButton(
                        label: AppStrings.retry,
                        expand: true,
                        onPressed: () {
                          controller.downloadAndInstall();
                        },
                      ),
                    ),
                  ],
                ),
              ],
            ),
            AppUpdatePhase.error => Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Text(
                  state.errorMessage ?? AppStrings.updateDownloadFailed,
                  style: textTheme.bodyMedium?.copyWith(color: scheme.error),
                ),
                const SizedBox(height: NotSpacing.md),
                NotButton(
                  label: AppStrings.retry,
                  expand: true,
                  onPressed: () {
                    if (release == null) {
                      controller.checkForUpdates(force: true);
                    } else {
                      controller.downloadAndInstall();
                    }
                  },
                ),
              ],
            ),
            _ => Row(
              children: [
                Expanded(
                  child: NotButton(
                    label: AppStrings.later,
                    variant: NotButtonVariant.outline,
                    expand: true,
                    onPressed: () {
                      controller.dismissCurrentRelease();
                      Navigator.of(context).pop();
                    },
                  ),
                ),
                const SizedBox(width: NotSpacing.sm),
                Expanded(
                  child: NotButton(
                    label: AppStrings.downloadAndInstall,
                    expand: true,
                    onPressed: release == null
                        ? null
                        : () {
                            controller.downloadAndInstall();
                          },
                  ),
                ),
              ],
            ),
          },
        ],
      ),
    );
  }
}
