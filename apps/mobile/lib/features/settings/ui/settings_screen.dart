import 'dart:io';

import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:intl/intl.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:material_ui/material_ui.dart';
import 'package:path_provider/path_provider.dart';

import '../../../core/api/api_error.dart';
import '../../../core/database/database_provider.dart';
import '../../../core/router/app_routes.dart';
import '../../../core/settings/code_ligatures_provider.dart';
import '../../../core/settings/code_theme_preset_provider.dart';
import '../../../core/settings/swipe_actions_provider.dart';
import '../../../core/settings/theme_mode_provider.dart';
import '../../../core/strings/app_strings.dart';
import '../../../core/theme/theme.dart';
import '../../../core/widgets/widgets.dart';
import '../../auth/data/auth_models.dart';
import '../../auth/providers/auth_controller.dart';
import '../../projects/data/project_model.dart';
import '../../projects/providers/projects_providers.dart';
import '../data/api_key_model.dart';
import '../data/app_update_model.dart';
import '../data/oauth_connections_repository.dart';
import '../providers/app_update_providers.dart';
import '../providers/oauth_connections_provider.dart';
import '../providers/settings_providers.dart';
import 'app_update_sheet.dart';

String _codeThemeLabel(CodeThemePreset preset) {
  return switch (preset) {
    CodeThemePreset.appTheme => AppStrings.codeThemeAppDefault,
    CodeThemePreset.oneDark => AppStrings.codeThemeOneDark,
    CodeThemePreset.githubDark => AppStrings.codeThemeGithubDark,
    CodeThemePreset.githubLight => AppStrings.codeThemeGithubLight,
    CodeThemePreset.catppuccinMocha => AppStrings.codeThemeCatppuccinMocha,
    CodeThemePreset.catppuccinLatte => AppStrings.codeThemeCatppuccinLatte,
  };
}

String _projectSwipeLabel(ProjectSwipeAction action) {
  return switch (action) {
    ProjectSwipeAction.pin => AppStrings.pin,
    ProjectSwipeAction.archive => AppStrings.archive,
    ProjectSwipeAction.delete => AppStrings.delete,
    ProjectSwipeAction.none => AppStrings.swipeActionNone,
  };
}

String _noteSwipeLabel(NoteSwipeAction action) {
  return switch (action) {
    NoteSwipeAction.pin => AppStrings.pin,
    NoteSwipeAction.move => AppStrings.moveToProject,
    NoteSwipeAction.delete => AppStrings.delete,
    NoteSwipeAction.none => AppStrings.swipeActionNone,
  };
}

IconData _projectSwipeIcon(ProjectSwipeAction action) {
  return switch (action) {
    ProjectSwipeAction.pin => LucideIcons.pin,
    ProjectSwipeAction.archive => LucideIcons.archive,
    ProjectSwipeAction.delete => LucideIcons.trash2,
    ProjectSwipeAction.none => LucideIcons.ban,
  };
}

IconData _noteSwipeIcon(NoteSwipeAction action) {
  return switch (action) {
    NoteSwipeAction.pin => LucideIcons.pin,
    NoteSwipeAction.move => LucideIcons.folderInput,
    NoteSwipeAction.delete => LucideIcons.trash2,
    NoteSwipeAction.none => LucideIcons.ban,
  };
}

class SettingsScreen extends ConsumerWidget {
  const SettingsScreen({super.key});

  Future<void> _confirmSignOut(BuildContext context, WidgetRef ref) async {
    final confirmed = await showDialog<bool>(
      context: context,
      useRootNavigator: true,
      builder: (dialogContext) {
        return AlertDialog(
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(NotRadius.xl4),
          ),
          title: const Text(AppStrings.signOutConfirmTitle),
          content: const Text(AppStrings.signOutConfirmBody),
          actions: [
            NotButton(
              label: AppStrings.cancel,
              variant: NotButtonVariant.outline,
              onPressed: () => Navigator.of(dialogContext).pop(false),
            ),
            NotButton(
              label: AppStrings.signOut,
              variant: NotButtonVariant.destructive,
              onPressed: () => Navigator.of(dialogContext).pop(true),
            ),
          ],
        );
      },
    );
    if (confirmed != true || !context.mounted) {
      return;
    }
    await ref.read(authControllerProvider.notifier).signOut();
  }

  Future<void> _exportData(BuildContext context, WidgetRef ref) async {
    final messenger = ScaffoldMessenger.maybeOf(context);
    try {
      final bytes = await ref.read(accountRepositoryProvider).exportZip();
      final directory = await getApplicationDocumentsDirectory();
      final dateStamp = DateFormat('yyyy-MM-dd').format(DateTime.now());
      final filename = 'not-export-$dateStamp.zip';
      final file = File('${directory.path}/$filename');
      await file.writeAsBytes(bytes, flush: true);
      if (messenger != null && messenger.mounted) {
        messenger
          ..hideCurrentSnackBar()
          ..showSnackBar(
            SnackBar(
              behavior: SnackBarBehavior.floating,
              content: Text('${AppStrings.exportDataSuccess}: $filename'),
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
    }
  }

  Future<void> _confirmDeleteAccount(
    BuildContext context,
    WidgetRef ref,
  ) async {
    final confirmed = await showDialog<bool>(
      context: context,
      useRootNavigator: true,
      builder: (dialogContext) => const _DeleteAccountConfirmDialog(),
    );
    if (confirmed != true || !context.mounted) {
      return;
    }
    final messenger = ScaffoldMessenger.maybeOf(context);
    try {
      await ref
          .read(accountRepositoryProvider)
          .deleteAccount(AppStrings.deleteAccountConfirmPhrase);
      try {
        await ref.read(appDatabaseProvider).clearAllUserData();
      } finally {
        await ref.read(authControllerProvider.notifier).signOut();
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
    }
  }

  Future<void> _pickSwipeAction<T>({
    required BuildContext context,
    required String title,
    required List<T> options,
    required T selected,
    required String Function(T) labelOf,
    required IconData Function(T) iconOf,
    required ValueChanged<T> onSelected,
  }) async {
    final scheme = context.colorScheme;
    final picked = await showNotBottomSheet<T>(
      context: context,
      title: title,
      builder: (sheetContext) {
        return Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            for (final option in options)
              ListTile(
                minTileHeight: NotSizes.minTouchTarget,
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(NotRadius.xl2),
                ),
                leading: Icon(
                  iconOf(option),
                  size: NotIconSize.md,
                  color: option == selected
                      ? scheme.primary
                      : scheme.onSurfaceVariant,
                ),
                title: Text(labelOf(option)),
                trailing: option == selected
                    ? Icon(
                        LucideIcons.check,
                        size: NotIconSize.md,
                        color: scheme.primary,
                      )
                    : null,
                onTap: () => Navigator.of(sheetContext).pop(option),
              ),
          ],
        );
      },
    );
    if (picked != null) {
      onSelected(picked);
    }
  }

  Future<void> _showCreateApiKeyFlow(
    BuildContext context,
    WidgetRef ref,
  ) async {
    final created = await showNotBottomSheet<CreatedApiKey>(
      context: context,
      title: AppStrings.createApiKey,
      builder: (sheetContext) => const _CreateApiKeySheetBody(),
    );
    if (created == null || !context.mounted) {
      return;
    }
    await showDialog<void>(
      context: context,
      useRootNavigator: true,
      barrierDismissible: false,
      builder: (dialogContext) => _OneTimeApiKeyDialog(created: created),
    );
  }

  Future<void> _confirmRevokeKey(
    BuildContext context,
    WidgetRef ref,
    ApiKeySummary apiKey,
  ) async {
    final confirmed = await showDialog<bool>(
      context: context,
      useRootNavigator: true,
      builder: (dialogContext) {
        return AlertDialog(
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(NotRadius.xl4),
          ),
          title: const Text(AppStrings.revokeApiKeyConfirmTitle),
          content: Text(
            '${apiKey.name}\n\n${AppStrings.revokeApiKeyConfirmBody}',
          ),
          actions: [
            NotButton(
              label: AppStrings.cancel,
              variant: NotButtonVariant.outline,
              onPressed: () => Navigator.of(dialogContext).pop(false),
            ),
            NotButton(
              label: AppStrings.revokeApiKey,
              variant: NotButtonVariant.destructive,
              onPressed: () => Navigator.of(dialogContext).pop(true),
            ),
          ],
        );
      },
    );
    if (confirmed != true || !context.mounted) {
      return;
    }

    final messenger = ScaffoldMessenger.maybeOf(context);
    try {
      await ref.read(apiKeysControllerProvider.notifier).revokeKey(apiKey.id);
      if (messenger != null && messenger.mounted) {
        messenger
          ..hideCurrentSnackBar()
          ..showSnackBar(
            const SnackBar(
              behavior: SnackBarBehavior.floating,
              content: Text(AppStrings.apiKeyRevoked),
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
    }
  }

  void _showMessage(BuildContext context, String message) {
    final messenger = ScaffoldMessenger.maybeOf(context);
    if (messenger != null && messenger.mounted) {
      messenger
        ..hideCurrentSnackBar()
        ..showSnackBar(
          SnackBar(behavior: SnackBarBehavior.floating, content: Text(message)),
        );
    }
  }

  Future<void> _confirmRevokeConnection(
    BuildContext context,
    WidgetRef ref,
    OAuthConnection connection,
  ) async {
    final confirmed = await showDialog<bool>(
      context: context,
      useRootNavigator: true,
      builder: (dialogContext) {
        return AlertDialog(
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(NotRadius.xl4),
          ),
          title: const Text(AppStrings.revokeConnectionConfirmTitle),
          content: Text(
            '${connection.displayName} (${connection.redirectHost}). ${AppStrings.revokeConnectionConfirmBody}',
          ),
          actions: [
            NotButton(
              label: AppStrings.cancel,
              variant: NotButtonVariant.outline,
              onPressed: () => Navigator.of(dialogContext).pop(false),
            ),
            NotButton(
              label: AppStrings.revokeConnection,
              variant: NotButtonVariant.destructive,
              onPressed: () => Navigator.of(dialogContext).pop(true),
            ),
          ],
        );
      },
    );
    if (confirmed != true || !context.mounted) {
      return;
    }

    try {
      await ref
          .read(oAuthConnectionsControllerProvider.notifier)
          .revokeConnection(connection.clientId);
      if (context.mounted) {
        _showMessage(context, AppStrings.connectionRevoked);
      }
    } on ApiError catch (error) {
      if (context.mounted) {
        _showMessage(context, error.message);
      }
    } on Object {
      if (context.mounted) {
        _showMessage(context, AppStrings.errorUnknown);
      }
    }
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final scheme = context.colorScheme;
    final textTheme = context.textTheme;
    final authState = ref.watch(authControllerProvider).value;
    final themeMode = ref.watch(themeModeSettingProvider);
    final projectSwipe = ref.watch(projectSwipeActionsProvider);
    final noteSwipe = ref.watch(noteSwipeActionsProvider);
    final apiKeysAsync = ref.watch(apiKeysProvider);
    final connectionsAsync = ref.watch(oauthConnectionsProvider);

    final user = authState is AuthenticatedState ? authState.user : null;
    final isOfflineSession =
        authState is AuthenticatedState && authState.isOfflineSession;

    return Scaffold(
      appBar: AppBar(title: const Text(AppStrings.settingsTitle)),
      body: ListView(
        padding: EdgeInsets.fromLTRB(
          NotSpacing.lg,
          NotSpacing.md,
          NotSpacing.lg,
          NotSpacing.xxl + MediaQuery.paddingOf(context).bottom,
        ),
        children: [
          const _SectionHeader(title: AppStrings.settingsAccountSection),
          const SizedBox(height: NotSpacing.sm),
          NotCard(
            size: NotCardSize.sm,
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                if (user != null) ...[
                  Row(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      NotProfileAvatar(
                        imageUrl: user.image,
                        name: user.name,
                        size: 40,
                      ),
                      const SizedBox(width: NotSpacing.md),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(user.name, style: textTheme.titleMedium),
                            if (user.email.isNotEmpty) ...[
                              const SizedBox(height: NotSpacing.xxs),
                              Text(
                                user.email,
                                style: textTheme.bodySmall?.copyWith(
                                  color: scheme.onSurfaceVariant,
                                ),
                              ),
                            ],
                            if (isOfflineSession) ...[
                              const SizedBox(height: NotSpacing.xs),
                              const NotBadge(
                                label: AppStrings.offlineSessionLabel,
                                icon: LucideIcons.wifiOff,
                                variant: NotBadgeVariant.doing,
                              ),
                            ],
                          ],
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: NotSpacing.md),
                ],
                NotButton(
                  label: AppStrings.signOut,
                  icon: LucideIcons.logOut,
                  variant: NotButtonVariant.destructive,
                  expand: true,
                  onPressed: () => _confirmSignOut(context, ref),
                ),
              ],
            ),
          ),
          const SizedBox(height: NotSpacing.xl),
          const _SectionHeader(title: AppStrings.settingsAppearanceSection),
          const SizedBox(height: NotSpacing.sm),
          NotSegmentedControl<ThemeMode>(
            selected: themeMode,
            onChanged: (mode) {
              ref.read(themeModeSettingProvider.notifier).setThemeMode(mode);
            },
            segments: const [
              NotSegment<ThemeMode>(
                value: ThemeMode.system,
                label: AppStrings.settingsThemeSystem,
                icon: LucideIcons.smartphone,
              ),
              NotSegment<ThemeMode>(
                value: ThemeMode.light,
                label: AppStrings.settingsThemeLight,
                icon: LucideIcons.sun,
              ),
              NotSegment<ThemeMode>(
                value: ThemeMode.dark,
                label: AppStrings.settingsThemeDark,
                icon: LucideIcons.moon,
              ),
            ],
          ),
          const SizedBox(height: NotSpacing.md),
          NotCard(
            size: NotCardSize.sm,
            color: scheme.surfaceContainer,
            borderColor: scheme.outlineVariant.withValues(alpha: 0.6),
            showShadow: false,
            padding: EdgeInsets.zero,
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                SwitchListTile(
                  contentPadding: const EdgeInsets.symmetric(
                    horizontal: NotSpacing.lg,
                    vertical: NotSpacing.xs,
                  ),
                  title: const Text(AppStrings.settingsCodeLigaturesTitle),
                  subtitle: Text(
                    AppStrings.settingsCodeLigaturesSubtitle,
                    style: NotTypography.monoStyle(
                      textTheme.bodySmall,
                      enableLigatures: ref.watch(codeLigaturesSettingProvider),
                      color: scheme.onSurfaceVariant,
                    ),
                  ),
                  value: ref.watch(codeLigaturesSettingProvider),
                  onChanged: (value) {
                    ref
                        .read(codeLigaturesSettingProvider.notifier)
                        .setEnabled(value);
                  },
                ),
                Divider(
                  height: NotBorder.width,
                  indent: NotSpacing.lg,
                  endIndent: NotSpacing.lg,
                  color: scheme.outlineVariant.withValues(alpha: 0.6),
                ),
                _SettingsActionRow(
                  label: AppStrings.settingsCodeThemeTitle,
                  value: _codeThemeLabel(
                    ref.watch(codeThemePresetSettingProvider),
                  ),
                  onTap: () => _pickSwipeAction<CodeThemePreset>(
                    context: context,
                    title: AppStrings.settingsCodeThemeTitle,
                    options: CodeThemePreset.values,
                    selected: ref.read(codeThemePresetSettingProvider),
                    labelOf: _codeThemeLabel,
                    iconOf: (_) => LucideIcons.palette,
                    onSelected: (preset) {
                      ref
                          .read(codeThemePresetSettingProvider.notifier)
                          .setPreset(preset);
                    },
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(height: NotSpacing.xl),
          const _SectionHeader(title: AppStrings.settingsSwipeSection),
          const SizedBox(height: NotSpacing.sm),
          NotCard(
            size: NotCardSize.sm,
            color: scheme.surfaceContainer,
            borderColor: scheme.outlineVariant.withValues(alpha: 0.6),
            showShadow: false,
            padding: EdgeInsets.zero,
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                _SettingsActionRow(
                  label: AppStrings.settingsProjectSwipeRight,
                  value: _projectSwipeLabel(projectSwipe.swipeRight),
                  onTap: () => _pickSwipeAction<ProjectSwipeAction>(
                    context: context,
                    title: AppStrings.settingsProjectSwipeRight,
                    options: ProjectSwipeAction.values,
                    selected: projectSwipe.swipeRight,
                    labelOf: _projectSwipeLabel,
                    iconOf: _projectSwipeIcon,
                    onSelected: (action) {
                      final current = ref.read(projectSwipeActionsProvider);
                      ref
                          .read(projectSwipeActionsProvider.notifier)
                          .updateConfig(current.copyWith(swipeRight: action));
                    },
                  ),
                ),
                Divider(
                  height: 1,
                  indent: NotSpacing.lg,
                  endIndent: NotSpacing.lg,
                  color: scheme.outlineVariant.withValues(alpha: 0.6),
                ),
                _SettingsActionRow(
                  label: AppStrings.settingsProjectSwipeLeft,
                  value: _projectSwipeLabel(projectSwipe.swipeLeft),
                  onTap: () => _pickSwipeAction<ProjectSwipeAction>(
                    context: context,
                    title: AppStrings.settingsProjectSwipeLeft,
                    options: ProjectSwipeAction.values,
                    selected: projectSwipe.swipeLeft,
                    labelOf: _projectSwipeLabel,
                    iconOf: _projectSwipeIcon,
                    onSelected: (action) {
                      final current = ref.read(projectSwipeActionsProvider);
                      ref
                          .read(projectSwipeActionsProvider.notifier)
                          .updateConfig(current.copyWith(swipeLeft: action));
                    },
                  ),
                ),
                Divider(
                  height: 1,
                  indent: NotSpacing.lg,
                  endIndent: NotSpacing.lg,
                  color: scheme.outlineVariant.withValues(alpha: 0.6),
                ),
                _SettingsActionRow(
                  label: AppStrings.settingsNoteSwipeRight,
                  value: _noteSwipeLabel(noteSwipe.swipeRight),
                  onTap: () => _pickSwipeAction<NoteSwipeAction>(
                    context: context,
                    title: AppStrings.settingsNoteSwipeRight,
                    options: NoteSwipeAction.values,
                    selected: noteSwipe.swipeRight,
                    labelOf: _noteSwipeLabel,
                    iconOf: _noteSwipeIcon,
                    onSelected: (action) {
                      final current = ref.read(noteSwipeActionsProvider);
                      ref
                          .read(noteSwipeActionsProvider.notifier)
                          .updateConfig(current.copyWith(swipeRight: action));
                    },
                  ),
                ),
                Divider(
                  height: 1,
                  indent: NotSpacing.lg,
                  endIndent: NotSpacing.lg,
                  color: scheme.outlineVariant.withValues(alpha: 0.6),
                ),
                _SettingsActionRow(
                  label: AppStrings.settingsNoteSwipeLeft,
                  value: _noteSwipeLabel(noteSwipe.swipeLeft),
                  onTap: () => _pickSwipeAction<NoteSwipeAction>(
                    context: context,
                    title: AppStrings.settingsNoteSwipeLeft,
                    options: NoteSwipeAction.values,
                    selected: noteSwipe.swipeLeft,
                    labelOf: _noteSwipeLabel,
                    iconOf: _noteSwipeIcon,
                    onSelected: (action) {
                      final current = ref.read(noteSwipeActionsProvider);
                      ref
                          .read(noteSwipeActionsProvider.notifier)
                          .updateConfig(current.copyWith(swipeLeft: action));
                    },
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(height: NotSpacing.xl),
          const _SectionHeader(
            title: AppStrings.settingsApiKeysSection,
            description: AppStrings.settingsApiKeysDescription,
          ),
          const SizedBox(height: NotSpacing.sm),
          NotCard(
            size: NotCardSize.sm,
            color: scheme.surfaceContainer,
            borderColor: scheme.outlineVariant.withValues(alpha: 0.6),
            showShadow: false,
            padding: EdgeInsets.zero,
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Padding(
                  padding: const EdgeInsets.all(NotSpacing.lg),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      apiKeysAsync.when(
                        loading: () => const Padding(
                          padding: EdgeInsets.symmetric(
                            vertical: NotSpacing.lg,
                          ),
                          child: Center(child: CircularProgressIndicator()),
                        ),
                        error: (error, _) => _ApiKeysStateBlock(
                          icon: error is NetworkError
                              ? LucideIcons.wifiOff
                              : LucideIcons.circleAlert,
                          title: AppStrings.errorLoadApiKeys,
                          description: error is ApiError
                              ? error.message
                              : AppStrings.errorUnknown,
                          actionLabel: AppStrings.retry,
                          onAction: () => ref.invalidate(apiKeysProvider),
                        ),
                        data: (keys) {
                          if (keys.isEmpty) {
                            return const _ApiKeysStateBlock(
                              icon: LucideIcons.keyRound,
                              title: AppStrings.emptyApiKeysTitle,
                              description: AppStrings.emptyApiKeysBody,
                            );
                          }
                          return Column(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              for (
                                var index = 0;
                                index < keys.length;
                                index += 1
                              ) ...[
                                if (index > 0)
                                  Divider(
                                    height: NotSpacing.xl,
                                    color: scheme.outlineVariant.withValues(
                                      alpha: 0.6,
                                    ),
                                  ),
                                _ApiKeyRow(
                                  apiKey: keys[index],
                                  onRevoke: () => _confirmRevokeKey(
                                    context,
                                    ref,
                                    keys[index],
                                  ),
                                ),
                              ],
                            ],
                          );
                        },
                      ),
                      const SizedBox(height: NotSpacing.md),
                      NotButton(
                        label: AppStrings.createApiKey,
                        icon: LucideIcons.plus,
                        variant: NotButtonVariant.secondary,
                        expand: true,
                        onPressed: () => _showCreateApiKeyFlow(context, ref),
                      ),
                    ],
                  ),
                ),
                Divider(
                  height: 1,
                  indent: NotSpacing.lg,
                  endIndent: NotSpacing.lg,
                  color: scheme.outlineVariant.withValues(alpha: 0.6),
                ),
                _SettingsActionRow(
                  label: AppStrings.agentActivityTitle,
                  value: '',
                  onTap: () {
                    GoRouter.maybeOf(context)?.push(AppRoutes.agentActivity);
                  },
                ),
              ],
            ),
          ),
          const SizedBox(height: NotSpacing.xl),
          const _SectionHeader(
            title: AppStrings.settingsConnectedAppsSection,
            description: AppStrings.settingsConnectedAppsDescription,
          ),
          const SizedBox(height: NotSpacing.sm),
          NotCard(
            size: NotCardSize.sm,
            color: scheme.surfaceContainer,
            borderColor: scheme.outlineVariant.withValues(alpha: 0.6),
            showShadow: false,
            child: connectionsAsync.when(
              loading: () => const Padding(
                padding: EdgeInsets.symmetric(vertical: NotSpacing.lg),
                child: Center(child: CircularProgressIndicator()),
              ),
              error: (error, _) => _ApiKeysStateBlock(
                icon: error is NetworkError
                    ? LucideIcons.wifiOff
                    : LucideIcons.circleAlert,
                title: AppStrings.errorLoadConnectedApps,
                description: error is ApiError
                    ? error.message
                    : AppStrings.errorUnknown,
                actionLabel: AppStrings.retry,
                onAction: () => ref.invalidate(oauthConnectionsProvider),
              ),
              data: (connections) {
                if (connections.isEmpty) {
                  return const _ApiKeysStateBlock(
                    icon: LucideIcons.plug,
                    title: AppStrings.emptyConnectedAppsTitle,
                    description: AppStrings.emptyConnectedAppsBody,
                  );
                }
                return Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    for (
                      var index = 0;
                      index < connections.length;
                      index += 1
                    ) ...[
                      if (index > 0)
                        Divider(
                          height: NotSpacing.xl,
                          color: scheme.outlineVariant.withValues(alpha: 0.6),
                        ),
                      _OAuthConnectionRow(
                        connection: connections[index],
                        onRevoke: () => _confirmRevokeConnection(
                          context,
                          ref,
                          connections[index],
                        ),
                      ),
                    ],
                  ],
                );
              },
            ),
          ),
          const SizedBox(height: NotSpacing.xl),
          const _SectionHeader(title: AppStrings.settingsDataSection),
          const SizedBox(height: NotSpacing.sm),
          NotCard(
            size: NotCardSize.sm,
            color: scheme.surfaceContainer,
            borderColor: scheme.outlineVariant.withValues(alpha: 0.6),
            showShadow: false,
            padding: EdgeInsets.zero,
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                _SettingsActionRow(
                  label: AppStrings.trashTitle,
                  value: '',
                  onTap: () {
                    GoRouter.maybeOf(context)?.push(AppRoutes.trash);
                  },
                ),
                Divider(
                  height: 1,
                  indent: NotSpacing.lg,
                  endIndent: NotSpacing.lg,
                  color: scheme.outlineVariant.withValues(alpha: 0.6),
                ),
                _SettingsActionRow(
                  label: AppStrings.exportDataTitle,
                  value: '',
                  onTap: () => _exportData(context, ref),
                ),
                Divider(
                  height: 1,
                  indent: NotSpacing.lg,
                  endIndent: NotSpacing.lg,
                  color: scheme.outlineVariant.withValues(alpha: 0.6),
                ),
                _SettingsActionRow(
                  label: AppStrings.deleteAccountTitle,
                  value: '',
                  isDestructive: true,
                  onTap: () => _confirmDeleteAccount(context, ref),
                ),
              ],
            ),
          ),
          const SizedBox(height: NotSpacing.xl),
          const _AppUpdatesSection(),
        ],
      ),
    );
  }
}

class _AppUpdatesSection extends ConsumerWidget {
  const _AppUpdatesSection();

  Future<void> _handleCheck(BuildContext context, WidgetRef ref) async {
    final messenger = ScaffoldMessenger.maybeOf(context);
    final release = await ref
        .read(appUpdateControllerProvider.notifier)
        .checkForUpdates(force: true);
    if (!context.mounted) {
      return;
    }
    if (release != null) {
      await showAppUpdateSheet(context);
      return;
    }
    final state = ref.read(appUpdateControllerProvider);
    final message = state.phase == AppUpdatePhase.error
        ? (state.errorMessage ?? AppStrings.updateCheckFailed)
        : AppStrings.appUpToDate;
    if (messenger != null && messenger.mounted) {
      messenger
        ..hideCurrentSnackBar()
        ..showSnackBar(
          SnackBar(behavior: SnackBarBehavior.floating, content: Text(message)),
        );
    }
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final state = ref.watch(appUpdateControllerProvider);
    final scheme = context.colorScheme;
    final isChecking = state.phase == AppUpdatePhase.checking;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        const _SectionHeader(title: AppStrings.appUpdatesSection),
        const SizedBox(height: NotSpacing.sm),
        NotCard(
          size: NotCardSize.sm,
          padding: EdgeInsets.zero,
          color: scheme.surfaceContainer,
          borderColor: scheme.outlineVariant.withValues(alpha: 0.6),
          showShadow: false,
          child: Column(
            children: [
              _SettingsActionRow(
                label: isChecking
                    ? AppStrings.checkingForUpdates
                    : AppStrings.checkForUpdates,
                value: '${AppStrings.appVersionLabel} ${state.currentVersion}',
                onTap: isChecking ? () {} : () => _handleCheck(context, ref),
              ),
              Divider(
                height: 1,
                indent: NotSpacing.lg,
                endIndent: NotSpacing.lg,
                color: scheme.outlineVariant.withValues(alpha: 0.6),
              ),
              SwitchListTile(
                contentPadding: const EdgeInsets.symmetric(
                  horizontal: NotSpacing.lg,
                  vertical: NotSpacing.xs,
                ),
                title: const Text(AppStrings.includeBetaReleases),
                subtitle: const Text(AppStrings.includeBetaReleasesSubtitle),
                value: state.includePrereleases,
                onChanged: (enabled) {
                  ref
                      .read(appUpdateControllerProvider.notifier)
                      .setIncludePrereleases(enabled);
                },
              ),
            ],
          ),
        ),
      ],
    );
  }
}

class _DeleteAccountConfirmDialog extends StatefulWidget {
  const _DeleteAccountConfirmDialog();

  @override
  State<_DeleteAccountConfirmDialog> createState() =>
      _DeleteAccountConfirmDialogState();
}

class _DeleteAccountConfirmDialogState
    extends State<_DeleteAccountConfirmDialog> {
  final TextEditingController _controller = TextEditingController();

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final matches =
        _controller.text.trim() == AppStrings.deleteAccountConfirmPhrase;
    return AlertDialog(
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(NotRadius.xl4),
      ),
      title: const Text(AppStrings.deleteAccountConfirmTitle),
      content: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          const Text(AppStrings.deleteAccountConfirmBody),
          const SizedBox(height: NotSpacing.md),
          TextField(
            controller: _controller,
            decoration: const InputDecoration(
              hintText: AppStrings.deleteAccountHint,
            ),
            onChanged: (_) => setState(() {}),
          ),
        ],
      ),
      actions: [
        NotButton(
          label: AppStrings.cancel,
          variant: NotButtonVariant.outline,
          onPressed: () => Navigator.of(context).pop(false),
        ),
        NotButton(
          label: AppStrings.deleteAccountTitle,
          variant: NotButtonVariant.destructive,
          onPressed: matches ? () => Navigator.of(context).pop(true) : null,
        ),
      ],
    );
  }
}

class _SectionHeader extends StatelessWidget {
  const _SectionHeader({required this.title, this.description});

  final String title;
  final String? description;

  @override
  Widget build(BuildContext context) {
    final textTheme = context.textTheme;
    final scheme = context.colorScheme;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(title, style: textTheme.titleMedium),
        if (description != null) ...[
          const SizedBox(height: NotSpacing.xxs),
          Text(
            description!,
            style: textTheme.bodySmall?.copyWith(
              color: scheme.onSurfaceVariant,
            ),
          ),
        ],
      ],
    );
  }
}

class _SettingsActionRow extends StatelessWidget {
  const _SettingsActionRow({
    required this.label,
    required this.value,
    required this.onTap,
    this.isDestructive = false,
  });

  final String label;
  final String value;
  final VoidCallback onTap;
  final bool isDestructive;

  @override
  Widget build(BuildContext context) {
    final scheme = context.colorScheme;
    final textTheme = context.textTheme;
    final foregroundColor = isDestructive ? scheme.error : null;

    return ListTile(
      minTileHeight: NotSizes.minTouchTarget + NotSpacing.xs,
      contentPadding: const EdgeInsets.symmetric(
        horizontal: NotSpacing.lg,
        vertical: NotSpacing.xxs,
      ),
      title: Text(
        label,
        style: textTheme.bodyMedium?.copyWith(color: foregroundColor),
      ),
      trailing: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Text(
            value,
            style: textTheme.labelMedium?.copyWith(
              color: isDestructive ? scheme.error : scheme.onSurfaceVariant,
            ),
          ),
          const SizedBox(width: NotSpacing.xs),
          Icon(
            LucideIcons.chevronRight,
            size: NotIconSize.sm,
            color: isDestructive ? scheme.error : scheme.onSurfaceVariant,
          ),
        ],
      ),
      onTap: onTap,
    );
  }
}

class _ApiKeyRow extends StatelessWidget {
  const _ApiKeyRow({required this.apiKey, required this.onRevoke});

  final ApiKeySummary apiKey;
  final VoidCallback onRevoke;

  @override
  Widget build(BuildContext context) {
    final scheme = context.colorScheme;
    final textTheme = context.textTheme;
    final expiryText = apiKey.expiresAt != null
        ? '${AppStrings.apiKeyExpiresLabel} ${DateFormat.yMMMd().format(apiKey.expiresAt!.toLocal())}'
        : AppStrings.apiKeyNoExpiryLabel;

    return Padding(
      padding: const EdgeInsets.symmetric(vertical: NotSpacing.xs),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.center,
        children: [
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Wrap(
                  spacing: NotSpacing.sm,
                  runSpacing: NotSpacing.xs,
                  crossAxisAlignment: WrapCrossAlignment.center,
                  children: [
                    Text(apiKey.name, style: textTheme.titleSmall),
                    NotBadge(
                      label: apiKey.scope == ApiKeyScope.readWrite
                          ? AppStrings.apiKeyScopeReadWrite
                          : AppStrings.apiKeyScopeReadOnly,
                      variant: apiKey.scope == ApiKeyScope.readWrite
                          ? NotBadgeVariant.doing
                          : NotBadgeVariant.outline,
                    ),
                    if (apiKey.projectIds != null &&
                        apiKey.projectIds!.isNotEmpty)
                      NotBadge(
                        label:
                            '${apiKey.projectIds!.length} ${apiKey.projectIds!.length == 1 ? AppStrings.apiKeyProjectSingular : AppStrings.apiKeyProjectsSelectedSuffix}',
                        variant: NotBadgeVariant.outline,
                      ),
                    if (!apiKey.enabled)
                      const NotBadge(
                        label: AppStrings.apiKeyDisabledLabel,
                        variant: NotBadgeVariant.outline,
                      ),
                  ],
                ),
                const SizedBox(height: NotSpacing.sm),
                Text(
                  '${apiKey.start}...',
                  style: textTheme.bodySmall?.copyWith(
                    color: scheme.onSurfaceVariant,
                    fontFamily: NotTypography.monoFamily,
                  ),
                ),
                const SizedBox(height: NotSpacing.xs),
                Text(
                  expiryText,
                  style: textTheme.bodySmall?.copyWith(
                    color: scheme.onSurfaceVariant,
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(width: NotSpacing.sm),
          NotButton(
            variant: NotButtonVariant.icon,
            icon: LucideIcons.trash2,
            semanticLabel: '${AppStrings.revokeApiKey} ${apiKey.name}',
            onPressed: onRevoke,
          ),
        ],
      ),
    );
  }
}

class _CreateApiKeySheetBody extends ConsumerStatefulWidget {
  const _CreateApiKeySheetBody();

  @override
  ConsumerState<_CreateApiKeySheetBody> createState() =>
      _CreateApiKeySheetBodyState();
}

class _CreateApiKeySheetBodyState
    extends ConsumerState<_CreateApiKeySheetBody> {
  final TextEditingController _nameController = TextEditingController();
  ApiKeyScope _scope = ApiKeyScope.readOnly;
  bool _allProjects = true;
  final Set<String> _selectedProjectIds = <String>{};
  String? _errorText;
  bool _submitting = false;

  @override
  void dispose() {
    _nameController.dispose();
    super.dispose();
  }

  Future<void> _submit() async {
    final trimmed = _nameController.text.trim();
    if (trimmed.isEmpty) {
      setState(() => _errorText = AppStrings.apiKeyNameRequired);
      return;
    }

    setState(() {
      _errorText = null;
      _submitting = true;
    });

    final scopedProjectIds = (!_allProjects && _selectedProjectIds.isNotEmpty)
        ? _selectedProjectIds.toList()
        : null;

    try {
      final created = await ref
          .read(apiKeysControllerProvider.notifier)
          .createKey(
            name: trimmed,
            scope: _scope,
            projectIds: scopedProjectIds,
          );
      if (mounted) {
        Navigator.of(context).pop(created);
      }
    } on ApiError catch (error) {
      if (mounted) {
        setState(() {
          _submitting = false;
          _errorText = error.message;
        });
      }
    } on Object {
      if (mounted) {
        setState(() {
          _submitting = false;
          _errorText = AppStrings.errorUnknown;
        });
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final projects =
        ref.watch(projectsStreamProvider(includeArchived: false)).value ??
        const <Project>[];
    final textTheme = context.textTheme;

    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        NotInput(
          label: AppStrings.apiKeyNameLabel,
          hintText: AppStrings.apiKeyNameHint,
          controller: _nameController,
          errorText: _errorText,
          autofocus: true,
          enabled: !_submitting,
          textInputAction: TextInputAction.done,
          onSubmitted: (_) => _submit(),
        ),
        const SizedBox(height: NotSpacing.md),
        NotSegmentedControl<ApiKeyScope>(
          selected: _scope,
          enabled: !_submitting,
          onChanged: (value) => setState(() => _scope = value),
          segments: const [
            NotSegment<ApiKeyScope>(
              value: ApiKeyScope.readOnly,
              label: AppStrings.apiKeyScopeReadOnly,
              icon: LucideIcons.eye,
            ),
            NotSegment<ApiKeyScope>(
              value: ApiKeyScope.readWrite,
              label: AppStrings.apiKeyScopeReadWrite,
              icon: LucideIcons.pencil,
            ),
          ],
        ),
        if (projects.isNotEmpty) ...[
          const SizedBox(height: NotSpacing.md),
          Text(AppStrings.apiKeyProjectsLabel, style: textTheme.labelLarge),
          const SizedBox(height: NotSpacing.xs),
          Wrap(
            spacing: NotSpacing.xs,
            runSpacing: NotSpacing.xs,
            children: [
              FilterChip(
                label: const Text(AppStrings.apiKeyAllProjects),
                selected: _allProjects,
                onSelected: _submitting
                    ? null
                    : (_) {
                        setState(() {
                          _allProjects = true;
                          _selectedProjectIds.clear();
                        });
                      },
              ),
              for (final project in projects)
                FilterChip(
                  label: Text(project.name),
                  selected:
                      !_allProjects && _selectedProjectIds.contains(project.id),
                  onSelected: _submitting
                      ? null
                      : (selected) {
                          setState(() {
                            _allProjects = false;
                            if (selected) {
                              _selectedProjectIds.add(project.id);
                            } else {
                              _selectedProjectIds.remove(project.id);
                              if (_selectedProjectIds.isEmpty) {
                                _allProjects = true;
                              }
                            }
                          });
                        },
                ),
            ],
          ),
        ],
        const SizedBox(height: NotSpacing.lg),
        Row(
          children: [
            Expanded(
              child: NotButton(
                label: AppStrings.cancel,
                variant: NotButtonVariant.outline,
                expand: true,
                onPressed: _submitting
                    ? null
                    : () => Navigator.of(context).pop(),
              ),
            ),
            const SizedBox(width: NotSpacing.sm),
            Expanded(
              child: NotButton(
                label: AppStrings.createApiKey,
                expand: true,
                isLoading: _submitting,
                onPressed: _submit,
              ),
            ),
          ],
        ),
      ],
    );
  }
}

class _ApiKeysStateBlock extends StatelessWidget {
  const _ApiKeysStateBlock({
    required this.icon,
    required this.title,
    required this.description,
    this.actionLabel,
    this.onAction,
  });

  final IconData icon;
  final String title;
  final String description;
  final String? actionLabel;
  final VoidCallback? onAction;

  @override
  Widget build(BuildContext context) {
    final scheme = context.colorScheme;
    final textTheme = context.textTheme;
    return Padding(
      padding: const EdgeInsets.symmetric(
        horizontal: NotSpacing.sm,
        vertical: NotSpacing.md,
      ),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Container(
            width: NotSizes.emptyMediaSize,
            height: NotSizes.emptyMediaSize,
            decoration: BoxDecoration(
              color: scheme.surfaceContainerHighest,
              borderRadius: BorderRadius.circular(NotRadius.xl),
            ),
            alignment: Alignment.center,
            child: Icon(icon, size: NotIconSize.lg, color: scheme.onSurface),
          ),
          const SizedBox(height: NotSpacing.md),
          Text(title, textAlign: TextAlign.center, style: textTheme.titleSmall),
          const SizedBox(height: NotSpacing.xs),
          Text(
            description,
            textAlign: TextAlign.center,
            style: textTheme.bodySmall?.copyWith(
              color: scheme.onSurfaceVariant,
            ),
          ),
          if (actionLabel != null && onAction != null) ...[
            const SizedBox(height: NotSpacing.md),
            NotButton(
              label: actionLabel,
              variant: NotButtonVariant.outline,
              onPressed: onAction,
            ),
          ],
        ],
      ),
    );
  }
}

class _OneTimeApiKeyDialog extends StatefulWidget {
  const _OneTimeApiKeyDialog({required this.created});

  final CreatedApiKey created;

  @override
  State<_OneTimeApiKeyDialog> createState() => _OneTimeApiKeyDialogState();
}

class _OneTimeApiKeyDialogState extends State<_OneTimeApiKeyDialog> {
  static const MethodChannel _sensitiveClipboardChannel = MethodChannel(
    'id.my.muzone.not_mobile/sensitive_clipboard',
  );

  bool _copied = false;

  Future<void> _copy() async {
    var copied = false;
    try {
      final handled = await _sensitiveClipboardChannel.invokeMethod<bool>(
        'copySensitive',
        {'text': widget.created.rawKey},
      );
      copied = handled == true;
    } on MissingPluginException {
      copied = false;
    } on PlatformException {
      copied = false;
    }
    if (!copied) {
      await Clipboard.setData(ClipboardData(text: widget.created.rawKey));
    }
    if (!mounted) {
      return;
    }
    setState(() => _copied = true);
  }

  @override
  Widget build(BuildContext context) {
    final scheme = context.colorScheme;
    final textTheme = context.textTheme;
    final notColors = context.notColors;

    return PopScope(
      canPop: false,
      child: AlertDialog(
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(NotRadius.xl4),
        ),
        title: const Text(AppStrings.apiKeyCreatedTitle),
        content: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Container(
                padding: const EdgeInsets.all(NotSpacing.md),
                decoration: BoxDecoration(
                  color: notColors.warningSoft,
                  borderRadius: BorderRadius.circular(NotRadius.xl2),
                ),
                child: Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Icon(
                      LucideIcons.triangleAlert,
                      size: NotIconSize.md,
                      color: notColors.warningSoftForeground,
                    ),
                    const SizedBox(width: NotSpacing.sm),
                    Expanded(
                      child: Text(
                        AppStrings.apiKeyCreatedWarning,
                        style: textTheme.bodySmall?.copyWith(
                          color: notColors.warningSoftForeground,
                        ),
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(height: NotSpacing.md),
              Container(
                padding: const EdgeInsets.all(NotSpacing.md),
                decoration: BoxDecoration(
                  color: scheme.surfaceContainerHighest,
                  borderRadius: BorderRadius.circular(NotRadius.xl2),
                ),
                child: SelectableText(
                  widget.created.rawKey,
                  style: textTheme.bodySmall?.copyWith(
                    fontFamily: NotTypography.monoFamily,
                  ),
                ),
              ),
            ],
          ),
        ),
        actions: [
          NotButton(
            label: _copied ? AppStrings.apiKeyCopied : AppStrings.copyApiKey,
            icon: _copied ? LucideIcons.check : LucideIcons.copy,
            onPressed: _copy,
          ),
          NotButton(
            label: AppStrings.doneLabel,
            variant: NotButtonVariant.outline,
            onPressed: () => Navigator.of(context).pop(),
          ),
        ],
      ),
    );
  }
}

class _OAuthConnectionRow extends StatelessWidget {
  const _OAuthConnectionRow({required this.connection, required this.onRevoke});

  final OAuthConnection connection;
  final VoidCallback onRevoke;

  @override
  Widget build(BuildContext context) {
    final scheme = context.colorScheme;
    final textTheme = context.textTheme;
    return Row(
      crossAxisAlignment: CrossAxisAlignment.center,
      children: [
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                connection.displayName,
                style: textTheme.titleSmall,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
              ),
              const SizedBox(height: NotSpacing.xxs),
              Text(
                connection.redirectHost,
                style: textTheme.bodySmall?.copyWith(
                  color: scheme.onSurfaceVariant,
                ),
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
              ),
              const SizedBox(height: NotSpacing.xs),
              NotBadge(
                label: connection.canWrite
                    ? AppStrings.oauthScopeReadWrite
                    : AppStrings.oauthScopeReadOnly,
                variant: connection.canWrite
                    ? NotBadgeVariant.doing
                    : NotBadgeVariant.neutral,
              ),
            ],
          ),
        ),
        const SizedBox(width: NotSpacing.sm),
        NotButton(
          label: AppStrings.revokeConnection,
          variant: NotButtonVariant.destructive,
          onPressed: onRevoke,
        ),
      ],
    );
  }
}
