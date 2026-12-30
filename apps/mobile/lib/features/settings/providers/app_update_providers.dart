import 'dart:async';

import 'package:dio/dio.dart';
import 'package:riverpod_annotation/riverpod_annotation.dart';

import '../../../core/platform/app_update_platform.dart';
import '../../../core/strings/app_strings.dart';
import '../data/app_update_model.dart';
import '../data/app_update_repository.dart';

part 'app_update_providers.g.dart';

const Duration _autoCheckCacheDuration = Duration(hours: 12);

@Riverpod(keepAlive: true)
AppUpdatePlatform appUpdatePlatform(Ref ref) {
  return const MethodChannelAppUpdatePlatform();
}

@Riverpod(keepAlive: true)
AppUpdateRepository appUpdateRepository(Ref ref) {
  return AppUpdateRepository();
}

@Riverpod(keepAlive: true)
class AppUpdateController extends _$AppUpdateController {
  CancelToken? _activeCancelToken;
  bool _initialized = false;

  @override
  AppUpdateState build() {
    ref.onDispose(() {
      _activeCancelToken?.cancel('disposed');
    });
    unawaited(_hydrate());
    return const AppUpdateState();
  }

  Future<void> _hydrate() async {
    if (_initialized) {
      return;
    }
    _initialized = true;
    final platform = ref.read(appUpdatePlatformProvider);
    final repository = ref.read(appUpdateRepositoryProvider);
    try {
      final installed = await platform.getAppVersion();
      final includePrereleases = await repository.readIncludePrereleases();
      if (!ref.mounted) {
        return;
      }
      state = state.copyWith(
        currentVersion: installed.versionName,
        includePrereleases: includePrereleases,
      );
    } on Object {
      return;
    }
  }

  Future<AppReleaseInfo?> checkForUpdates({bool force = false}) async {
    if (state.phase == AppUpdatePhase.checking ||
        state.phase == AppUpdatePhase.downloading) {
      return null;
    }
    await _hydrate();
    final platform = ref.read(appUpdatePlatformProvider);
    final repository = ref.read(appUpdateRepositoryProvider);

    if (!force) {
      final lastCheckedAt = await repository.readLastCheckedAt();
      if (lastCheckedAt != null &&
          DateTime.now().toUtc().difference(lastCheckedAt.toUtc()) <
              _autoCheckCacheDuration) {
        return null;
      }
    }

    state = state.copyWith(
      phase: AppUpdatePhase.checking,
      clearErrorMessage: true,
    );

    try {
      final installed = await platform.getAppVersion();
      final includePrereleases = await repository.readIncludePrereleases();
      final currentSemVer =
          SemVer.tryParse(installed.versionName) ??
          const SemVer(major: 0, minor: 0, patch: 0);
      final latest = await repository.fetchLatestRelease(
        includePrereleases: includePrereleases,
      );
      await repository.writeLastCheckedAt(DateTime.now().toUtc());
      if (!ref.mounted) {
        return null;
      }
      if (latest == null || latest.version.compareTo(currentSemVer) <= 0) {
        state = state.copyWith(
          phase: AppUpdatePhase.upToDate,
          currentVersion: installed.versionName,
          includePrereleases: includePrereleases,
          clearAvailableRelease: true,
          clearDownloadProgress: true,
        );
        return null;
      }

      final dismissedTag = await repository.readDismissedTag();
      if (!force && dismissedTag == latest.tagName) {
        state = state.copyWith(
          phase: AppUpdatePhase.available,
          currentVersion: installed.versionName,
          includePrereleases: includePrereleases,
          availableRelease: latest,
          clearDownloadProgress: true,
        );
        return null;
      }

      state = state.copyWith(
        phase: AppUpdatePhase.available,
        currentVersion: installed.versionName,
        includePrereleases: includePrereleases,
        availableRelease: latest,
        clearDownloadProgress: true,
      );
      return latest;
    } on Object {
      if (!ref.mounted) {
        return null;
      }
      state = state.copyWith(
        phase: AppUpdatePhase.error,
        errorMessage: AppStrings.updateCheckFailed,
      );
      return null;
    }
  }

  Future<void> setIncludePrereleases(bool enabled) async {
    final repository = ref.read(appUpdateRepositoryProvider);
    await repository.writeIncludePrereleases(enabled);
    if (!ref.mounted) {
      return;
    }
    state = state.copyWith(includePrereleases: enabled);
  }

  Future<void> dismissCurrentRelease() async {
    final tagName = state.availableRelease?.tagName;
    if (tagName == null) {
      return;
    }
    await ref.read(appUpdateRepositoryProvider).writeDismissedTag(tagName);
  }

  Future<void> openPermissionSettings() async {
    await ref.read(appUpdatePlatformProvider).openUnknownSourcesSettings();
  }

  void cancelDownload() {
    _activeCancelToken?.cancel('user_cancelled');
    _activeCancelToken = null;
  }

  Future<void> downloadAndInstall() async {
    final release = state.availableRelease;
    if (release == null || state.phase == AppUpdatePhase.downloading) {
      return;
    }
    final platform = ref.read(appUpdatePlatformProvider);
    final repository = ref.read(appUpdateRepositoryProvider);

    final canInstall = await platform.canRequestPackageInstalls();
    if (!ref.mounted) {
      return;
    }
    if (!canInstall) {
      state = state.copyWith(
        phase: AppUpdatePhase.permissionRequired,
        clearErrorMessage: true,
      );
      return;
    }

    final cancelToken = CancelToken();
    _activeCancelToken = cancelToken;
    state = state.copyWith(
      phase: AppUpdatePhase.downloading,
      downloadProgress: 0,
      clearErrorMessage: true,
    );

    try {
      final filePath = await repository.downloadApk(
        release: release,
        cancelToken: cancelToken,
        onProgress: (received, total) {
          if (!ref.mounted || total <= 0) {
            return;
          }
          final clamped = (received / total).clamp(0.0, 1.0);
          state = state.copyWith(
            phase: AppUpdatePhase.downloading,
            downloadProgress: clamped,
          );
        },
      );
      if (!ref.mounted) {
        return;
      }
      state = state.copyWith(
        phase: AppUpdatePhase.installing,
        downloadProgress: 1,
      );
      await platform.installApk(
        filePath: filePath,
        expectedSha256: release.sha256,
      );
      if (!ref.mounted) {
        return;
      }
      state = state.copyWith(
        phase: AppUpdatePhase.available,
        clearDownloadProgress: true,
      );
    } on DioException catch (error) {
      if (!ref.mounted) {
        return;
      }
      if (CancelToken.isCancel(error)) {
        state = state.copyWith(
          phase: AppUpdatePhase.available,
          clearDownloadProgress: true,
          clearErrorMessage: true,
        );
        return;
      }
      state = state.copyWith(
        phase: AppUpdatePhase.error,
        clearDownloadProgress: true,
        errorMessage: AppStrings.updateDownloadFailed,
      );
    } on AppUpdateInstallException catch (error) {
      if (!ref.mounted) {
        return;
      }
      state = state.copyWith(
        phase: AppUpdatePhase.error,
        clearDownloadProgress: true,
        errorMessage: error.reason == AppUpdateInstallFailure.checksumMismatch
            ? AppStrings.updateChecksumFailed
            : AppStrings.updateDownloadFailed,
      );
    } on Object {
      if (!ref.mounted) {
        return;
      }
      state = state.copyWith(
        phase: AppUpdatePhase.error,
        clearDownloadProgress: true,
        errorMessage: AppStrings.updateDownloadFailed,
      );
    } finally {
      if (identical(_activeCancelToken, cancelToken)) {
        _activeCancelToken = null;
      }
    }
  }
}
